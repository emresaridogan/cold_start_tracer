import 'dart:convert';
import 'dart:io';

import '../export/cold_start_benchmark_report.dart';

/// Result of analyzing an Android `screenrecord` MP4 for Visual TTFD and filmstrip frames.
final class ScreenRecordingAnalysis {
  /// Creates an analysis result.
  const ScreenRecordingAnalysis({
    this.visualTtfdMs,
    this.launchStartOffsetMs,
    this.filmstrip = const <FilmstripFrame>[],
  });

  /// Detected Visual TTFD (time from leaving Home screen until the first usable
  /// content screen visually settles), in milliseconds.
  final double? visualTtfdMs;

  /// Video timestamp (ms) where the app launch visually began.
  final double? launchStartOffsetMs;

  /// Extracted JPEG thumbnails at `0, interval, 2*interval, ...` relative to launch.
  final List<FilmstripFrame> filmstrip;
}

/// Abstraction over video frame extraction / Visual TTFD analysis for testing.
abstract interface class ScreenRecordingAnalyzer {
  /// Analyzes [videoPath] and extracts Visual TTFD + filmstrip thumbnails.
  Future<ScreenRecordingAnalysis> analyze({
    required String videoPath,
    required double frameIntervalSeconds,
    required double maxDurationSeconds,
    required double expectedLaunchOffsetMs,
    int thumbnailWidth = 220,
  });
}

/// Host-native [ScreenRecordingAnalyzer]:
/// - On macOS: compiles & caches a tiny Swift `AVFoundation` helper (zero external installs).
/// - On Linux/Windows (or if `swiftc` is absent): falls back to `ffmpeg` if on PATH.
final class NativeScreenRecordingAnalyzer implements ScreenRecordingAnalyzer {
  /// Creates a native analyzer.
  NativeScreenRecordingAnalyzer({String? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? Directory.systemTemp.path;

  final String _cacheDirectory;
  String? _compiledHelperPath;

  static const String _helperCacheName = 'cst_video_analyzer_v3';

  @override
  Future<ScreenRecordingAnalysis> analyze({
    required String videoPath,
    required double frameIntervalSeconds,
    required double maxDurationSeconds,
    required double expectedLaunchOffsetMs,
    int thumbnailWidth = 220,
  }) async {
    if (Platform.isMacOS) {
      final binary = await _ensureSwiftHelper();
      if (binary != null) {
        return _runSwiftHelper(
          binary: binary,
          videoPath: videoPath,
          frameIntervalSeconds: frameIntervalSeconds,
          maxDurationSeconds: maxDurationSeconds,
          expectedLaunchOffsetMs: expectedLaunchOffsetMs,
          thumbnailWidth: thumbnailWidth,
        );
      }
    }

    if (await _hasExecutable('ffmpeg')) {
      return _runFfmpegFallback(
        videoPath: videoPath,
        frameIntervalSeconds: frameIntervalSeconds,
        maxDurationSeconds: maxDurationSeconds,
        expectedLaunchOffsetMs: expectedLaunchOffsetMs,
        thumbnailWidth: thumbnailWidth,
      );
    }

    return const ScreenRecordingAnalysis();
  }

  Future<String?> _ensureSwiftHelper() async {
    if (_compiledHelperPath != null &&
        File(_compiledHelperPath!).existsSync()) {
      return _compiledHelperPath;
    }

    final binPath =
        '$_cacheDirectory${Platform.pathSeparator}$_helperCacheName';
    final binFile = File(binPath);
    if (binFile.existsSync()) {
      _compiledHelperPath = binPath;
      return binPath;
    }

    final srcPath =
        '$_cacheDirectory${Platform.pathSeparator}$_helperCacheName.swift';
    File(srcPath).writeAsStringSync(_swiftAnalyzerSource);

    try {
      final compile = await Process.run('swiftc', <String>[
        '-O',
        srcPath,
        '-o',
        binPath,
      ]);
      if (compile.exitCode == 0 && binFile.existsSync()) {
        _compiledHelperPath = binPath;
        return binPath;
      }
    } on ProcessException {
      return null;
    }
    return null;
  }

  Future<ScreenRecordingAnalysis> _runSwiftHelper({
    required String binary,
    required String videoPath,
    required double frameIntervalSeconds,
    required double maxDurationSeconds,
    required double expectedLaunchOffsetMs,
    required int thumbnailWidth,
  }) async {
    final result = await Process.run(binary, <String>[
      videoPath,
      frameIntervalSeconds.toStringAsFixed(3),
      maxDurationSeconds.toStringAsFixed(3),
      (expectedLaunchOffsetMs / 1000.0).toStringAsFixed(3),
      '$thumbnailWidth',
    ]);
    if (result.exitCode != 0) {
      return const ScreenRecordingAnalysis();
    }
    return parseAnalyzerJsonOutput(result.stdout.toString());
  }

  Future<ScreenRecordingAnalysis> _runFfmpegFallback({
    required String videoPath,
    required double frameIntervalSeconds,
    required double maxDurationSeconds,
    required double expectedLaunchOffsetMs,
    required int thumbnailWidth,
  }) async {
    final workDir = Directory.systemTemp.createTempSync('cst_ffmpeg_');
    try {
      // Sample frames at 10 fps as tiny 64x112 raw grayscale for Visual TTFD detection.
      final grayPath = '${workDir.path}${Platform.pathSeparator}frames.gray';
      final grayRes = await Process.run('ffmpeg', <String>[
        '-y',
        '-v',
        'error',
        '-i',
        videoPath,
        '-vf',
        'fps=10,crop=iw*0.96:ih*0.86:iw*0.02:ih*0.08,scale=64:112,format=gray',
        '-f',
        'rawvideo',
        grayPath,
      ]);
      if (grayRes.exitCode != 0 || !File(grayPath).existsSync()) {
        return const ScreenRecordingAnalysis();
      }

      final bytes = File(grayPath).readAsBytesSync();
      const width = 64;
      const height = 112;
      const frameSize = width * height;
      final frameCount = bytes.length ~/ frameSize;
      if (frameCount < 2) return const ScreenRecordingAnalysis();

      final frames = <List<int>>[
        for (var i = 0; i < frameCount; i++)
          bytes.sublist(i * frameSize, (i + 1) * frameSize),
      ];
      final timestamps = <double>[for (var i = 0; i < frameCount; i++) i * 0.1];
      final timing = detectVisualLaunchAndTtfd(
        frames: frames,
        timestampsSec: timestamps,
        expectedLaunchSec: expectedLaunchOffsetMs / 1000.0,
        frameWidth: width,
        frameHeight: height,
      );

      final filmstrip = <FilmstripFrame>[];
      final maxSec =
          maxDurationSeconds < (timestamps.last - timing.launchStartSec)
              ? maxDurationSeconds
              : (timestamps.last - timing.launchStartSec).clamp(0.0, 60.0);

      final steps = (maxSec / frameIntervalSeconds).floor();
      for (var k = 0; k <= steps; k++) {
        final offsetSec = k * frameIntervalSeconds;
        final seekSec =
            k == 0
                ? (timing.launchStartSec - 0.15).clamp(0.0, timestamps.last)
                : (timing.launchStartSec + offsetSec).clamp(
                  0.0,
                  timestamps.last,
                );
        final outJpg = '${workDir.path}${Platform.pathSeparator}f_$k.jpg';
        final shot = await Process.run('ffmpeg', <String>[
          '-y',
          '-v',
          'error',
          '-ss',
          seekSec.toStringAsFixed(3),
          '-i',
          videoPath,
          '-frames:v',
          '1',
          '-vf',
          'scale=$thumbnailWidth:-2',
          '-q:v',
          '6',
          outJpg,
        ]);
        if (shot.exitCode == 0 && File(outJpg).existsSync()) {
          filmstrip.add(
            FilmstripFrame(
              offsetMs: (offsetSec * 1000).roundToDouble(),
              jpegBase64: base64Encode(File(outJpg).readAsBytesSync()),
            ),
          );
        }
      }

      return ScreenRecordingAnalysis(
        visualTtfdMs: timing.visualTtfdMs,
        launchStartOffsetMs: timing.launchStartSec * 1000.0,
        filmstrip: List<FilmstripFrame>.unmodifiable(filmstrip),
      );
    } finally {
      if (workDir.existsSync()) workDir.deleteSync(recursive: true);
    }
  }

  static Future<bool> _hasExecutable(String name) async {
    try {
      final res = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        <String>[name],
      );
      return res.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }
}

/// Pure Dart Visual TTFD detector over downscaled grayscale frames.
///
/// Combines a visual completeness curve against the settled content screen
/// with spatial edge richness so that:
/// - Static splash screens (low detail, centered logo) are not mistaken for
///   loaded content when a richer home screen appears later.
/// - Subtle animations, shimmers, blinking cursors, or late lazy-loaded
///   thumbnails (affecting <10% of the screen) do not delay TTFD.
/// - Auto-sliding hero banners / carousels on an already-settled rich screen
///   preserve the earlier settled TTFD.
/// - Blank trailing white/black frames after the screen settled are rejected.
({double launchStartSec, double? visualTtfdMs}) detectVisualLaunchAndTtfd({
  required List<List<int>> frames,
  required List<double> timestampsSec,
  required double expectedLaunchSec,
  int frameWidth = 64,
  int frameHeight = 112,
  double? totalDurationSec,
  double launchMeanThreshold = 0.025,
  double launchChangedRatioThreshold = 0.03,
}) {
  if (frames.isEmpty || frames.length != timestampsSec.length) {
    return (launchStartSec: expectedLaunchSec, visualTtfdMs: null);
  }
  if (frames.length == 1) {
    return (launchStartSec: timestampsSec.first, visualTtfdMs: null);
  }

  // 1. Pick Home-screen baseline frame right before expectedLaunchSec.
  var homeIdx = 0;
  for (var i = 0; i < timestampsSec.length; i++) {
    if (timestampsSec[i] <= expectedLaunchSec) {
      homeIdx = i;
    } else {
      break;
    }
  }
  final homeFrame = frames[homeIdx];

  // 2. Scan forward to detect launch transition away from Home.
  final searchStartSec = (expectedLaunchSec - 0.25).clamp(0.0, double.infinity);
  var launchIdx = homeIdx;
  var foundLaunch = false;
  for (var i = homeIdx; i < frames.length; i++) {
    if (timestampsSec[i] < searchStartSec) continue;
    final delta = _frameDelta(homeFrame, frames[i]);
    if (delta.mean > launchMeanThreshold ||
        delta.changedRatio > launchChangedRatioThreshold) {
      launchIdx = i;
      foundLaunch = true;
      break;
    }
  }
  final launchStartSec =
      foundLaunch ? timestampsSec[launchIdx] : expectedLaunchSec;

  final videoEndSec =
      totalDurationSec != null && totalDurationSec > timestampsSec.last
          ? totalDurationSec
          : timestampsSec.last;

  // 3. Precompute richness & Home similarity for all post-launch frames.
  final richnessList = List<double>.filled(frames.length, 0);
  final bandsList = List<int>.filled(frames.length, 0);
  final matchesHomeList = List<bool>.filled(frames.length, false);

  var peakRichness = 0.0;
  var hasAnyNonHome = false;
  for (var i = launchIdx; i < frames.length; i++) {
    final vsHome = _frameDelta(frames[i], homeFrame);
    final isHome = vsHome.mean <= 0.015 && vsHome.changedRatio <= 0.03;
    matchesHomeList[i] = isHome;
    if (!isHome) {
      hasAnyNonHome = true;
      final r = _visualRichness(
        frames[i],
        width: frameWidth,
        height: frameHeight,
      );
      richnessList[i] = r.richness;
      bandsList[i] = r.activeBands;
      if (r.richness > peakRichness) peakRichness = r.richness;
    }
  }

  if (!hasAnyNonHome) {
    return (launchStartSec: launchStartSec, visualTtfdMs: null);
  }

  // If the recording ended back on the Home screen and no sustained rich screen
  // appeared earlier, treat as a crash back to Home.
  if (matchesHomeList.last) {
    final hasRichPrior = _hasSustainedRichUi(
      launchIdx: launchIdx,
      timestampsSec: timestampsSec,
      matchesHome: matchesHomeList,
      bands: bandsList,
    );
    if (!hasRichPrior) {
      return (launchStartSec: launchStartSec, visualTtfdMs: null);
    }
  }

  // 4. Pick the reference settled content frame:
  //    Walk backwards from the end, skipping Home frames and blank/degenerate
  //    trailing frames (<35% of peak richness).
  var refIdx = frames.length - 1;
  while (refIdx > launchIdx &&
      (matchesHomeList[refIdx] ||
          (peakRichness > 0.01 &&
              richnessList[refIdx] < peakRichness * 0.35))) {
    refIdx--;
  }
  if (matchesHomeList[refIdx]) {
    return (launchStartSec: launchStartSec, visualTtfdMs: null);
  }

  final refFrame = frames[refIdx];
  final refRichness = richnessList[refIdx];

  // 5. Visual completeness walk-back from refIdx:
  //    Find the earliest frame from which the UI stays >=90% visually complete
  //    compared to refFrame (absorbing subtle animations, shimmers, blinking
  //    cursors, and tiny late-loading thumbnails) while maintaining >=75% of
  //    refFrame's spatial edge richness (preventing fallback onto white/blank
  //    splashes).
  var settledIdx = refIdx;
  for (var i = refIdx - 1; i >= launchIdx; i--) {
    if (matchesHomeList[i]) break;
    final d = _frameDelta(frames[i], refFrame, pixelThreshold: 16);
    final matchRatio = 1.0 - d.changedRatio;
    final richnessOk =
        refRichness <= 0.005 || richnessList[i] >= refRichness * 0.75;
    if ((matchRatio >= 0.90 || d.mean <= 0.025) && richnessOk) {
      settledIdx = i;
    } else {
      break;
    }
  }

  // 6. Handle large late UI changes on an already-settled rich screen (e.g. an
  //    auto-sliding hero banner / carousel changing 15–45% of the screen a few
  //    seconds after the home screen already settled).
  if (settledIdx > launchIdx && bandsList[settledIdx] >= 3) {
    final earlier = _findEarlierSameRichScreen(
      frames: frames,
      timestampsSec: timestampsSec,
      richness: richnessList,
      bands: bandsList,
      matchesHome: matchesHomeList,
      launchIdx: launchIdx,
      settledIdx: settledIdx,
      videoEndSec: videoEndSec,
    );
    if (earlier != null) {
      settledIdx = earlier;
    }
  }

  final ttfdMs = ((timestampsSec[settledIdx] - launchStartSec) * 1000.0).clamp(
    0.0,
    double.infinity,
  );
  return (launchStartSec: launchStartSec, visualTtfdMs: ttfdMs);
}

bool _hasSustainedRichUi({
  required int launchIdx,
  required List<double> timestampsSec,
  required List<bool> matchesHome,
  required List<int> bands,
}) {
  double? runStart;
  for (var i = launchIdx; i < timestampsSec.length; i++) {
    if (!matchesHome[i] && bands[i] >= 3) {
      runStart ??= timestampsSec[i];
      if (timestampsSec[i] - runStart >= 0.8) return true;
    } else {
      runStart = null;
    }
  }
  return false;
}

int? _findEarlierSameRichScreen({
  required List<List<int>> frames,
  required List<double> timestampsSec,
  required List<double> richness,
  required List<int> bands,
  required List<bool> matchesHome,
  required int launchIdx,
  required int settledIdx,
  required double videoEndSec,
}) {
  var targetIdx = settledIdx;
  while (targetIdx > launchIdx) {
    final targetFrame = frames[targetIdx];
    final targetRichness = richness[targetIdx];

    // Scan backwards through contiguous frames that share >=55% layout with
    // targetFrame and already possess rich UI (>=3 vertical bands, >=70% richness).
    var candidateStart = targetIdx;
    for (var i = targetIdx - 1; i >= launchIdx; i--) {
      if (matchesHome[i]) break;
      final d = _frameDelta(frames[i], targetFrame, pixelThreshold: 16);
      final matchRatio = 1.0 - d.changedRatio;
      final isSameRichScreen =
          bands[i] >= 3 &&
          richness[i] >= targetRichness * 0.70 &&
          matchRatio >= 0.55;
      if (isSameRichScreen) {
        candidateStart = i;
      } else {
        break;
      }
    }

    if (candidateStart < targetIdx) {
      final candidateDur =
          timestampsSec[targetIdx] - timestampsSec[candidateStart];
      if (candidateDur >= 0.8) {
        targetIdx = candidateStart;
        continue;
      }
    }
    break;
  }

  return targetIdx < settledIdx ? targetIdx : null;
}

({double richness, int activeBands}) _visualRichness(
  List<int> gray, {
  required int width,
  required int height,
}) {
  if (gray.length < width * height || width < 2 || height < 2) {
    if (gray.length < 2) return (richness: 0, activeBands: 0);
    var edges = 0;
    for (var i = 0; i < gray.length - 1; i++) {
      if ((gray[i] - gray[i + 1]).abs() > 16) edges++;
    }
    final ratio = edges / (gray.length - 1);
    return (richness: ratio, activeBands: ratio > 0.02 ? 4 : 0);
  }

  const bandCount = 8;
  final bandEdges = List<int>.filled(bandCount, 0);
  final bandPixels = List<int>.filled(bandCount, 0);
  var totalEdges = 0;
  var totalPixels = 0;

  for (var y = 0; y < height - 1; y++) {
    final band = (y * bandCount) ~/ (height - 1);
    final row = y * width;
    final nextRow = (y + 1) * width;
    for (var x = 0; x < width - 1; x++) {
      final px = gray[row + x];
      final dx = (px - gray[row + x + 1]).abs();
      final dy = (px - gray[nextRow + x]).abs();
      totalPixels++;
      bandPixels[band]++;
      if (dx > 16 || dy > 16) {
        totalEdges++;
        bandEdges[band]++;
      }
    }
  }

  if (totalPixels == 0) return (richness: 0, activeBands: 0);
  var activeBands = 0;
  for (var b = 0; b < bandCount; b++) {
    if (bandPixels[b] > 0 && (bandEdges[b] / bandPixels[b]) > 0.02) {
      activeBands++;
    }
  }
  final edgeDensity = totalEdges / totalPixels;
  final richness = edgeDensity * (0.5 + 0.5 * (activeBands / bandCount));
  return (richness: richness, activeBands: activeBands);
}

({double mean, double changedRatio}) _frameDelta(
  List<int> a,
  List<int> b, {
  int pixelThreshold = 12,
}) {
  final len = a.length < b.length ? a.length : b.length;
  if (len == 0) return (mean: 0, changedRatio: 0);
  var sum = 0;
  var changed = 0;
  for (var i = 0; i < len; i++) {
    final diff = (a[i] - b[i]).abs();
    sum += diff;
    if (diff > pixelThreshold) changed++;
  }
  return (mean: sum / (len * 255.0), changedRatio: changed / len);
}

/// Parses JSON stdout emitted by the Swift helper binary.
ScreenRecordingAnalysis parseAnalyzerJsonOutput(String rawJson) {
  final trimmed = rawJson.trim();
  if (trimmed.isEmpty) return const ScreenRecordingAnalysis();
  final decoded = jsonDecode(trimmed);
  if (decoded is! Map<Object?, Object?>) {
    return const ScreenRecordingAnalysis();
  }
  final visualTtfdRaw = decoded['visualTtfdMs'];
  final launchStartRaw = decoded['launchStartOffsetMs'];
  final framesRaw = decoded['filmstrip'];
  final filmstrip = <FilmstripFrame>[];
  if (framesRaw is List<Object?>) {
    for (final item in framesRaw) {
      if (item is Map<Object?, Object?>) {
        final offset = item['offsetMs'];
        final b64 = item['jpegBase64'];
        if (offset is num && b64 is String && b64.isNotEmpty) {
          filmstrip.add(
            FilmstripFrame(offsetMs: offset.toDouble(), jpegBase64: b64),
          );
        }
      }
    }
  }
  return ScreenRecordingAnalysis(
    visualTtfdMs: visualTtfdRaw is num ? visualTtfdRaw.toDouble() : null,
    launchStartOffsetMs:
        launchStartRaw is num ? launchStartRaw.toDouble() : null,
    filmstrip: List<FilmstripFrame>.unmodifiable(filmstrip),
  );
}

const String _swiftAnalyzerSource = r'''
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO

struct FrameSample {
  let timeSec: Double
  let gray: [UInt8]
}

struct DeltaResult {
  let mean: Double
  let changedRatio: Double
}

struct RichnessResult {
  let richness: Double
  let activeBands: Int
}

func frameDelta(_ a: [UInt8], _ b: [UInt8], pixelThreshold: Int = 12) -> DeltaResult {
  let n = min(a.count, b.count)
  if n == 0 { return DeltaResult(mean: 0, changedRatio: 0) }
  var sum = 0
  var changed = 0
  for i in 0..<n {
    let d = abs(Int(a[i]) - Int(b[i]))
    sum += d
    if d > pixelThreshold { changed += 1 }
  }
  return DeltaResult(
    mean: Double(sum) / (Double(n) * 255.0),
    changedRatio: Double(changed) / Double(n)
  )
}

func visualRichness(_ gray: [UInt8], width: Int, height: Int) -> RichnessResult {
  guard gray.count >= width * height, width >= 2, height >= 2 else {
    return RichnessResult(richness: 0, activeBands: 0)
  }
  let bandCount = 8
  var bandEdges = [Int](repeating: 0, count: bandCount)
  var bandPixels = [Int](repeating: 0, count: bandCount)
  var totalEdges = 0
  var totalPixels = 0

  for y in 0..<(height - 1) {
    let band = (y * bandCount) / (height - 1)
    let row = y * width
    let nextRow = (y + 1) * width
    for x in 0..<(width - 1) {
      let px = Int(gray[row + x])
      let dx = abs(px - Int(gray[row + x + 1]))
      let dy = abs(px - Int(gray[nextRow + x]))
      totalPixels += 1
      bandPixels[band] += 1
      if dx > 16 || dy > 16 {
        totalEdges += 1
        bandEdges[band] += 1
      }
    }
  }
  guard totalPixels > 0 else { return RichnessResult(richness: 0, activeBands: 0) }
  var activeBands = 0
  for b in 0..<bandCount {
    if bandPixels[b] > 0 && Double(bandEdges[b]) / Double(bandPixels[b]) > 0.02 {
      activeBands += 1
    }
  }
  let edgeDensity = Double(totalEdges) / Double(totalPixels)
  let richness = edgeDensity * (0.5 + 0.5 * (Double(activeBands) / Double(bandCount)))
  return RichnessResult(richness: richness, activeBands: activeBands)
}

func sampleGrayscale(pixelBuffer: CVPixelBuffer, outW: Int, outH: Int) -> [UInt8] {
  CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
  defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

  let width = CVPixelBufferGetWidth(pixelBuffer)
  let height = CVPixelBufferGetHeight(pixelBuffer)
  let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
  guard let base = CVPixelBufferGetBaseAddress(pixelBuffer)?.assumingMemoryBound(to: UInt8.self),
        width > 0, height > 0 else {
    return []
  }

  // Crop out top 8% (status bar), bottom 6% (nav bar), and 2% side edges.
  let minX = Int(Double(width) * 0.02)
  let maxX = max(minX + 1, Int(Double(width) * 0.98))
  let minY = Int(Double(height) * 0.08)
  let maxY = max(minY + 1, Int(Double(height) * 0.94))
  let spanX = maxX - minX
  let spanY = maxY - minY

  var out = [UInt8](repeating: 0, count: outW * outH)
  for oy in 0..<outH {
    let sy = min(height - 1, minY + (oy * spanY) / outH)
    let rowOffset = sy * bytesPerRow
    for ox in 0..<outW {
      let sx = min(width - 1, minX + (ox * spanX) / outW)
      let px = rowOffset + sx * 4
      // 32BGRA -> B=0, G=1, R=2
      let b = Int(base[px])
      let g = Int(base[px + 1])
      let r = Int(base[px + 2])
      out[oy * outW + ox] = UInt8((r * 77 + g * 150 + b * 29) >> 8)
    }
  }
  return out
}

func jpegBase64(from cgImage: CGImage, targetWidth: Int) -> String? {
  let srcW = cgImage.width
  let srcH = cgImage.height
  guard srcW > 0, srcH > 0 else { return nil }
  let dstW = min(targetWidth, srcW)
  let dstH = max(1, Int((Double(srcH) * Double(dstW) / Double(srcW)).rounded()))

  let colorSpace = CGColorSpaceCreateDeviceRGB()
  let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
  guard let ctx = CGContext(
    data: nil,
    width: dstW,
    height: dstH,
    bitsPerComponent: 8,
    bytesPerRow: dstW * 4,
    space: colorSpace,
    bitmapInfo: bitmapInfo
  ) else { return nil }
  ctx.interpolationQuality = .high
  ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
  guard let resized = ctx.makeImage() else { return nil }

  let data = NSMutableData()
  guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
    return nil
  }
  let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.78]
  CGImageDestinationAddImage(dest, resized, opts as CFDictionary)
  guard CGImageDestinationFinalize(dest) else { return nil }
  return (data as Data).base64EncodedString()
}

let args = CommandLine.arguments
guard args.count >= 6 else {
  fputs("Usage: analyzer <videoPath> <intervalSec> <maxDurSec> <expectedLaunchSec> <thumbWidth>\n", stderr)
  exit(2)
}

let videoPath = args[1]
let intervalSec = max(0.1, Double(args[2]) ?? 0.5)
let maxDurSec = max(1.0, Double(args[3]) ?? 8.0)
let expectedLaunchSec = max(0.0, Double(args[4]) ?? 0.35)
let thumbWidth = max(80, Int(args[5]) ?? 220)

let sampleW = 64
let sampleH = 112

let asset = AVURLAsset(url: URL(fileURLWithPath: videoPath))
let durationSec = CMTimeGetSeconds(asset.duration)
guard let track = asset.tracks(withMediaType: .video).first, durationSec.isFinite, durationSec > 0 else {
  print("{}")
  exit(0)
}

var samples: [FrameSample] = []
do {
  let reader = try AVAssetReader(asset: asset)
  let outputSettings: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
  ]
  let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
  output.alwaysCopiesSampleData = false
  reader.add(output)
  reader.startReading()

  var lastSampledTime = -1.0
  while let sb = output.copyNextSampleBuffer() {
    let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sb))
    guard pts.isFinite else { continue }
    if pts - lastSampledTime < 0.04, !samples.isEmpty {
      continue
    }
    if let pb = CMSampleBufferGetImageBuffer(sb) {
      let gray = sampleGrayscale(pixelBuffer: pb, outW: sampleW, outH: sampleH)
      if !gray.isEmpty {
        samples.append(FrameSample(timeSec: pts, gray: gray))
        lastSampledTime = pts
      }
    }
  }
} catch {
  fputs("Reader error: \(error)\n", stderr)
  exit(1)
}

guard !samples.isEmpty else {
  print("{}")
  exit(0)
}

// 1. Find Home baseline frame right before expectedLaunchSec.
var homeIdx = 0
for i in 0..<samples.count {
  if samples[i].timeSec <= expectedLaunchSec {
    homeIdx = i
  } else {
    break
  }
}
let homeGray = samples[homeIdx].gray

// 2. Detect launch start (first frame diverging from Home).
let searchStart = max(0.0, expectedLaunchSec - 0.25)
var launchIdx = homeIdx
var foundLaunch = false
for i in homeIdx..<samples.count {
  if samples[i].timeSec < searchStart { continue }
  let d = frameDelta(homeGray, samples[i].gray)
  if d.mean > 0.025 || d.changedRatio > 0.03 {
    launchIdx = i
    foundLaunch = true
    break
  }
}
let launchStartSec = foundLaunch ? samples[launchIdx].timeSec : expectedLaunchSec

// 3. Precompute richness & Home similarity for all post-launch frames.
var richnessArr = [Double](repeating: 0, count: samples.count)
var bandsArr = [Int](repeating: 0, count: samples.count)
var matchesHomeArr = [Bool](repeating: false, count: samples.count)
var peakRichness = 0.0
var hasAnyNonHome = false

for i in launchIdx..<samples.count {
  let vsHome = frameDelta(samples[i].gray, homeGray)
  let isHome = vsHome.mean <= 0.015 && vsHome.changedRatio <= 0.03
  matchesHomeArr[i] = isHome
  if !isHome {
    hasAnyNonHome = true
    let r = visualRichness(samples[i].gray, width: sampleW, height: sampleH)
    richnessArr[i] = r.richness
    bandsArr[i] = r.activeBands
    if r.richness > peakRichness { peakRichness = r.richness }
  }
}

func hasSustainedRichUi() -> Bool {
  var runStart: Double? = nil
  for i in launchIdx..<samples.count {
    if !matchesHomeArr[i] && bandsArr[i] >= 3 {
      if runStart == nil { runStart = samples[i].timeSec }
      if samples[i].timeSec - (runStart ?? samples[i].timeSec) >= 0.8 {
        return true
      }
    } else {
      runStart = nil
    }
  }
  return false
}

var visualTtfdMs: Double? = nil
if hasAnyNonHome && (!matchesHomeArr[samples.count - 1] || hasSustainedRichUi()) {
  // 4. Pick reference settled content frame, skipping Home and blank trailing frames.
  var refIdx = samples.count - 1
  while refIdx > launchIdx &&
    (matchesHomeArr[refIdx] || (peakRichness > 0.01 && richnessArr[refIdx] < peakRichness * 0.35)) {
    refIdx -= 1
  }

  if !matchesHomeArr[refIdx] {
    let refGray = samples[refIdx].gray
    let refRichness = richnessArr[refIdx]

    // 5. Visual completeness walk-back (>=90% pixel match + >=75% richness).
    var settledIdx = refIdx
    if refIdx > launchIdx {
      for i in stride(from: refIdx - 1, through: launchIdx, by: -1) {
        if matchesHomeArr[i] { break }
        let d = frameDelta(samples[i].gray, refGray, pixelThreshold: 16)
        let matchRatio = 1.0 - d.changedRatio
        let richnessOk = refRichness <= 0.005 || richnessArr[i] >= refRichness * 0.75
        if (matchRatio >= 0.90 || d.mean <= 0.025) && richnessOk {
          settledIdx = i
        } else {
          break
        }
      }
    }

    // 6. Step back over late carousel slides / minor changes on already-settled rich UI.
    if settledIdx > launchIdx && bandsArr[settledIdx] >= 3 {
      var targetIdx = settledIdx
      while targetIdx > launchIdx {
        let targetGray = samples[targetIdx].gray
        let targetRichness = richnessArr[targetIdx]
        var candidateStart = targetIdx
        for i in stride(from: targetIdx - 1, through: launchIdx, by: -1) {
          if matchesHomeArr[i] { break }
          let d = frameDelta(samples[i].gray, targetGray, pixelThreshold: 16)
          let matchRatio = 1.0 - d.changedRatio
          let isSameRich =
            bandsArr[i] >= 3 &&
            richnessArr[i] >= targetRichness * 0.70 &&
            matchRatio >= 0.55
          if isSameRich {
            candidateStart = i
          } else {
            break
          }
        }
        if candidateStart < targetIdx &&
           (samples[targetIdx].timeSec - samples[candidateStart].timeSec) >= 0.8 {
          targetIdx = candidateStart
          continue
        }
        break
      }
      settledIdx = targetIdx
    }

    visualTtfdMs = max(0.0, (samples[settledIdx].timeSec - launchStartSec) * 1000.0)
  }
}

// 7. Extract upright JPEG thumbnails at 0, interval, 2*interval...
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)

let lastValidSampleSec = samples[samples.count - 1].timeSec
let availableSpan = max(0.0, min(durationSec, lastValidSampleSec) - launchStartSec)
let stripEnd = min(maxDurSec, max(availableSpan, (visualTtfdMs ?? 1000.0) / 1000.0))
let stepCount = Int(floor((stripEnd + 0.0001) / intervalSec))

var filmstrip: [[String: Any]] = []
for k in 0...stepCount {
  let offsetSec = Double(k) * intervalSec
  let rawTarget = k == 0
    ? max(0.0, launchStartSec - 0.15)
    : (launchStartSec + offsetSec)
  let clampedTarget = min(max(0.0, rawTarget), max(0.0, lastValidSampleSec))
  let cmTime = CMTime(seconds: clampedTarget, preferredTimescale: 600)
  if let cgImg = try? generator.copyCGImage(at: cmTime, actualTime: nil),
     let b64 = jpegBase64(from: cgImg, targetWidth: thumbWidth) {
    filmstrip.append([
      "offsetMs": (offsetSec * 1000.0).rounded(),
      "jpegBase64": b64
    ])
  }
}

var outputObj: [String: Any] = [
  "launchStartOffsetMs": (launchStartSec * 1000.0).rounded(),
  "filmstrip": filmstrip
]
if let ttfd = visualTtfdMs {
  outputObj["visualTtfdMs"] = (ttfd * 10.0).rounded() / 10.0
}

if let jsonData = try? JSONSerialization.data(withJSONObject: outputObj, options: []),
   let jsonStr = String(data: jsonData, encoding: .utf8) {
  print(jsonStr)
} else {
  print("{}")
}
''';
