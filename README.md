# `cold_start_tracer`

Dart ve Flutter uygulamalarında **Cold Start** (soğuk başlatma), **TTID** (*Time to Initial Display*) ve **TTFD** (*Time to Full Display*) metriklerini monolitik `Stopwatch` tabanlı zaman çizelgesi (waterfall) olarak ölçen, dışa bağımlılığı olmayan yerel performans izleme paketidir.

## Özellikler

- **TTID (Time To Initial Display):** Uygulamanın ilk görüntüyü kullanıcıya gösterene kadar geçen süre.
- **TTFD (Time To Full Display):** Uygulamanın tamamen yüklenip kullanıcı etkileşimine hazır hale gelmesine kadar geçen süre.
- **Saf Dart Başlangıç Ölçümü:** `WidgetsFlutterBinding.ensureInitialized()` ve `runApp()` çağrılarından önce `main()` içinde başlatılabilir.
- **Otomatik TTID Yakalama:** `ColdStartTtidObserver` ile ilk çizilen kare (*first frame*) otomatik olarak kaydedilir.
- **Bildirimsel TTFD Sınırı:** `TtfdScope`, `TtfdController` ve `TtfdBoundary` ile ilk anlamlı verinin ekrana basıldığı anı tek seferlik ve güvenli biçimde işaretler.
- **Senkron ve Asenkron Span Takibi:** `startSpan` / `endSpan` ve `traceAsync` ile özel başlatma adımlarını (`bootstrap`, `binding`, `ttid`, `ttfd`, `custom`) ölçer.
- **Sınırlı Bellek Kullanımı:** `InMemoryColdStartTracer` varsayılan üst sınır (`TracerLimits.maxSpanCount`) ile bellek taşmasını önler; kesilen kayıt sayısını `truncatedCount` alanında raporlar.
- **Dışa Aktarma (Export):** `ColdStartJsonExporter` ile PII içermeyen JSON çıktısı, `ColdStartConsoleExporter` ile yerelleştirilebilir (`TracerExportLabels`) ASCII waterfall konsol raporu üretir.
- **Clean Architecture Uyumu:** `domain`, `data` ve `presentation` katmanları izoledir.

## Gereksinimler

- Dart SDK: `^3.12.0`
- Flutter: `>=3.24.0`

## Kurulum

Bu paket proje içi yerel paket (`publish_to: none`) olarak yapılandırılmıştır. Kullanmak istediğiniz Flutter uygulamasının `pubspec.yaml` dosyasına `path` bağımlılığı olarak ekleyin:

```yaml
dependencies:
  flutter:
    sdk: flutter
  cold_start_tracer:
    path: packages/cold_start_tracer
```

Ardından bağımlılıkları yükleyin:

```bash
flutter pub get
```

## Kullanım

### 1. `main()` İçinde Oturumu Başlatma ve TTID Bağlama

Ölçümün en erken aşamadan başlaması için `InMemoryColdStartTracer` örneğini `WidgetsFlutterBinding.ensureInitialized()` öncesinde oluşturun:

```dart
import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/widgets.dart';

void main() {
  // 1. Oturumu başlatın
  final tracer = InMemoryColdStartTracer()..startSession();

  // 2. Bootstrap aşamasını ölçün
  final bootstrapSpan = tracer.startSpan(
    name: 'app_bootstrap',
    phase: ColdStartPhase.bootstrap,
  );
  // Başlatma yapılandırmaları...
  tracer.endSpan(bootstrapSpan);

  // 3. Flutter binding aşamasını ölçün
  final bindingSpan = tracer.startSpan(
    name: 'flutter_binding',
    phase: ColdStartPhase.binding,
  );
  WidgetsFlutterBinding.ensureInitialized();
  tracer.endSpan(bindingSpan);

  // 4. İlk kare (TTID) gözlemcisini bağlayın
  final ttidObserver = ColdStartTtidObserver(repository: tracer)
    ..attach(spanName: 'first_frame_ttid');

  runApp(MyApp(tracer: tracer, ttidObserver: ttidObserver));
}
```

### 2. Asenkron İşlemleri İzleme (`traceAsync`)

Başlatma sırasında çalışan asenkron görevleri (konfigürasyon okuma, önbellek ısıtma, oturum doğrulama vb.) `traceAsync` ile sarabilirsiniz. Hata oluştuğunda span otomatik olarak `TraceSpanStatus.failed` olarak işaretlenir ve hata yeniden fırlatılır:

```dart
final config = await tracer.traceAsync(
  name: 'load_remote_config',
  phase: ColdStartPhase.custom,
  metadata: const {'source': 'cache'},
  action: () async {
    return await configService.load();
  },
);
```

### 3. TTFD (Time to Full Display) Ölçümü

`TtfdController` örneğini `TtfdScope` ile widget ağacına sağlayın ve ana içeriği `TtfdBoundary` ile sarın. `isDataReady` değeri `true` olduktan sonraki ilk karede TTFD otomatik olarak işaretlenir:

```dart
class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.tracer, required this.ttidObserver});

  final InMemoryColdStartTracer tracer;
  final ColdStartTtidObserver ttidObserver;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final TtfdController _ttfdController;

  @override
  void initState() {
    super.initState();
    _ttfdController = TtfdController(repository: widget.tracer);
  }

  @override
  void dispose() {
    _ttfdController.dispose();
    widget.ttidObserver.dispose();
    widget.tracer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TtfdScope(
      controller: _ttfdController,
      child: const HomeScreen(),
    );
  }
}
```

Ekran içinde `TtfdBoundary` kullanımı:

```dart
TtfdBoundary(
  isDataReady: !isLoading && items.isNotEmpty,
  spanName: 'home_screen_ttfd',
  child: ItemListView(items: items),
)
```

### 4. Raporu Dinleme ve Dışa Aktarma

Anlık raporu `tracer.getReport()` ile alabilir veya `tracer.watchReport()` stream'i üzerinden canlı dinleyebilirsiniz.

JSON veya konsol waterfall çıktısı üretmek için `ExportColdStartReportUseCase` kullanın:

```dart
final exportUseCase = ExportColdStartReportUseCase(
  repository: tracer,
  formatter: const ColdStartConsoleExporter(),
);

// JSON çıktısı
final jsonReport = exportUseCase.exportJson();

// Yerelleştirilmiş konsol waterfall çıktısı
final consoleReport = exportUseCase.exportConsole(
  labels: TracerExportLabels(
    reportTitle: 'Cold Start Raporu',
    ttidLabel: 'TTID',
    ttfdLabel: 'TTFD',
    totalLabel: 'Toplam',
    notRecordedLabel: 'Kaydedilmedi',
    phaseLabelBuilder: (phase) => phase.name,
    statusLabelBuilder: (status) => status.name,
    durationFormatter: (ms) => '${ms.toStringAsFixed(1)} ms',
    truncatedNoticeBuilder: (count) => '$count eski kayıt bellek sınırı nedeniyle kırpıldı.',
  ),
);
```

Konsol çıktısı örneği:

```text
Cold Start Raporu

TTID: 120.5 ms
TTFD: 350.2 ms
Toplam: 470.7 ms

Aşamalar:
 - app_bootstrap: 50.1 ms
 - flutter_binding: 30.2 ms
 - first_frame_ttid: 120.5 ms
 - home_screen_ttfd: 350.2 ms

Durumlar:
 - app_bootstrap: tamamlandı
 - flutter_binding: tamamlandı
 - first_frame_ttid: tamamlandı
 - home_screen_ttfd: tamamlandı

Not: 2 eski kayıt bellek sınırı nedeniyle kırpıldı.
```

Temsili bir konsol raporu örneği:

```text
TTID: 3942.7 ms | TTFD: 12446.6 ms | Total: 12446.6 ms
            [binding] flutter_binding (completed) |#.......................| 50.5 ms
            [bootstrap] offline_services (completed) |######..................| 3189.1 ms
            [bootstrap] restore_preferences (completed) |......#.................| 12.4 ms
            [custom] app_startup (completed) |......#################.| 8807.0 ms
            [ttid] splash (completed) |.......#................| 0.0 ms
            [ttfd] app_ready (completed) |.......................#| 0.0 ms
```

## Mimari Yapı

```text
lib/
├── cold_start_tracer.dart          # Public API barrel dosyası
└── src/
    ├── domain/                     # Saf Dart katmanı (Flutter bağımlılığı yok)
    │   ├── constants/              # TracerLimits
    │   ├── entities/               # ColdStartPhase, ColdStartReport, TraceSpan, TracerExportLabels
    │   ├── repositories/           # ColdStartTracerRepository
    │   └── usecases/               # RecordTraceSpanUseCase, ExportColdStartReportUseCase
    ├── data/                       # Uygulama ve dışa aktarım katmanı
    │   ├── clocks/                 # MonotonicClock
    │   ├── exporters/              # ColdStartJsonExporter, ColdStartConsoleExporter
    │   └── repositories/           # InMemoryColdStartTracer
    └── presentation/               # Flutter yaşam döngüsü ve widget katmanı
        ├── bindings/               # ColdStartTtidObserver
        ├── controllers/            # TtfdController
        └── widgets/                # TtfdScope, TtfdBoundary
```

## Yaşam Döngüsü ve Dikkat Edilmesi Gerekenler

- Kullanım bittiğinde `TtfdController.dispose()`, `ColdStartTtidObserver.dispose()` ve `InMemoryColdStartTracer.dispose()` çağrılarını yapın.
- Yeni bir ölçüm oturumu başlatmak için `tracer.reset()` ardından `tracer.startSession()`, `ttidObserver.reset()` ve `ttfdController.reset()` çağırabilirsiniz.
- Konsol çıktılarında sabit metin kullanmak yerine `TracerExportLabels` üzerinden uygulamanızın `l10n` metinlerini enjekte edin.
