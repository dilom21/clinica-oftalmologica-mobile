# Sprint 5 — Lista de espera del paciente

## Entrega

Flutter 3.47.1 estable y Dart 3.13.1. Rama `dev-jerez`. Se conserva la
arquitectura StatefulWidget/ChangeNotifier, HttpClient de `package:http`,
TokenStorage y las vistas de citas existentes. No se añadieron paquetes,
no se cambiaron pubspec.yaml/lock, firma Android ni URL desplegada.

Se restauraron versiones exactas con `flutter pub get --enforce-lockfile`:
la caché inicial tenía dependencias ausentes y el primer análisis produjo 95
incidencias de importación/tipos. No se realizó upgrade. El aviso de symlinks
de Windows no impidió las pruebas ni la compilación de Android.

## Pantallas y navegación

- Citas → **Lista de espera** → solicitudes activas e historial filtrable → ofertas.
- Agendar → respuesta válida sin intervalos → **Ingresar a lista de espera**.
  Conserva médico y fecha; no aparece por carga, error o falta de horario base.
- Registro → confirmación → **Consultar Mis solicitudes**.
- Oferta → GET de detalle → confirmar aceptación o rechazo → estado real.
- Oferta aceptada → **Consultar cita asignada**, reutilizando `CitaDetallePage`.
- CU39/bandeja, acción de aviso en primer plano y selección push/local → detalle
  de oferta con la sesión y clínica vigentes.

No se añadió otra opción a la barra inferior. El listado combina solicitudes
y ofertas mediante un selector interno. El historial completo permanece
disponible, incluidos estados finalizados. Los nombres de oftalmólogos se
obtienen del catálogo; si falla, se usa el identificador real.

Se reutilizan CitasColores, MensajeEstado, modelos de agenda/cita, AgendaService,
FondoCitas a través del agendamiento existente, diálogos y selectores Material.
La pantalla utiliza SafeArea, scroll, campos accesibles y confirmaciones.

## Contratos

Fuente: esquemas Pydantic/router/servicios/pruebas de API, documentación y
`lista_espera_contratos.json`; también se consultó la documentación Angular.

Prefijo `/agenda-citas/lista-espera`:

| Método | Recurso | Resultado |
| --- | --- | --- |
| POST | `/solicitudes` | 201, `{solicitud, servidor_ahora}` |
| GET | `/mis-solicitudes` | Paginación de solicitudes propias |
| PATCH | `/solicitudes/{id}/cancelar` | Solicitud resultante |
| GET | `/mis-ofertas` | Paginación de ofertas propias |
| GET | `/ofertas/{id}` | `{oferta, servidor_ahora}` |
| POST | `/ofertas/{id}/aceptar` | `{oferta, cita, servidor_ahora}` |
| POST | `/ofertas/{id}/rechazar` | Oferta resultante |

No se consumen los endpoints administrativos de lista de espera desde la app.
Se reutilizan `/agenda-citas/oftalmologos`, `/disponibilidad`, `/citas`,
`/citas/{id}` y los endpoints existentes de notificaciones.

Los GET propios admiten `estado`, `page`, `page_size`; se solicitan 20 registros
por página. Se usan `items,total,page,page_size,total_pages,servidor_ahora`.
Al cambiar filtro se vuelve a página 1; respuestas de filtros anteriores no
reemplazan las vigentes. Se ajusta la página si deja de existir.

POST solo envía médico, fecha, inicio, fin y motivo opcional. Nunca envía el
paciente ni tenant: el servidor los resuelve desde JWT. Las solicitudes propias
no contienen paciente_id; las ofertas propias tampoco incluyen el paciente
original ni la vacante administrativa.

Modelos: PreferenciaEspera, SolicitudEspera, OfertaEspera, PaginaEspera,
SolicitudOperacion, OfertaOperacion y EstadoEspera. Se conservan los estados
canónicos y se presentan etiquetas en español. Una respuesta incompleta no
se convierte en datos ficticios: se informa error y se consulta el estado.
La cita de aceptación se valida y reutiliza el modelo Cita existente.

## Registro y operaciones

La fecha clínica es DATE y las horas son locales de Bolivia, sin convertirlas
con la zona del teléfono. Los instantes ISO requieren zona y se normalizan UTC;
su presentación usa UTC-4. Se validan futuro, franja mínima 30 minutos, orden,
precisión de minutos y motivo máximo 255 caracteres.

El horizonte efectivo es configurable en backend (90 días por defecto,
máximo absoluto 365). No hay un endpoint que lo publique: el cliente limita
al máximo absoluto y el servidor verifica el horizonte efectivo, sin inventar
una configuración de la clínica. También comprueba disponibilidad compatible.
Un 409 explica que puede existir una solicitud activa o un turno convencional
y ofrece revisar solicitudes y volver al agendamiento. Se conservan preferencias
ante errores recuperables.

Cancelar requiere confirmación y avisa del efecto sobre una oferta pendiente.
Aceptar y rechazar requieren confirmación y bloqueo de doble envío. El rechazo
no cancela la solicitud: se consulta su resultado. La aceptación no envía un
POST adicional de agendamiento. Ante timeout/conexión perdida se marca resultado
incierto y se consulta el detalle antes de volver a actuar. La aceptación
repetida utiliza la idempotencia del backend y conserva el mismo cita_id.

Tras una operación se consultan solicitudes/ofertas y el detalle afectado.
Una aceptación invalida las vistas existentes de Inicio/Mis citas mediante el
callback del módulo o una revisión sin datos clínicos para el caso de push.
El flujo no implementa FIFO, selección de candidatos ni expiración persistida.

## Contador y ciclo de vida

RelojOferta ancla `servidor_ahora` con Stopwatch monotónico y compensa media
latencia hasta cinco segundos. No depende del reloj civil para descontar el
tiempo. Muestra minutos/segundos y cero sin negativos. A cero deshabilita las
acciones y consulta el backend una vez por oferta/vencimiento; no cambia su
estado local a EXPIRADA como sustituto de la respuesta real.

Se actualiza mientras la pantalla está visible y se consulta moderadamente
cada 30 segundos; no se repiten solicitudes cada segundo. Al volver del segundo
plano se sincroniza con el servidor. Las pantallas comparten un controlador
cuando pertenecen al mismo flujo; se retira el temporizador al cerrar la última
vista. Se liberan listeners, recursos propios y respuestas tras dispose.

## Sesión y errores

HttpClient reutiliza la URL de ApiConfig, JWT de TokenStorage y la clínica de
la sesión segura. Cada petición compara una huella de token/clínica antes de
publicar su resultado. El controlador invalida sus datos si cambia la sesión,
sin cerrar por accidente la nueva sesión. Se descartan callbacks antiguos,
resultados de filtros anteriores y operaciones tras dispose. Los datos de
lista de espera no se persisten en disco ni se escriben en logs.

401 limpia datos e invoca el flujo de sesión inválida; 403 bloquea nuevas
consultas y vacía la información. 404 cubre identificador inexistente o ajeno;
409 provoca reconciliación; 400/422 explican preferencias inválidas; 503 indica
tenant no disponible o funcionalidad no habilitada. Se presentan carga, vacío,
error de red, timeout, reintento, actualización manual y pull-to-refresh.

## CU39, FCM y navegación local

El backend emite tipo `ACTUALIZACION_OPERATIVA` con datos:

```json
{"pantalla":"oferta_cita","oferta_id":7,"seccion":"lista_espera","accion":"ver"}
```

Solo se reconoce un identificador entero positivo con pantalla/sección/acción
canónicas. Payload genérico, malformado o incompleto no abre ofertas. En bandeja
se verifica además el tipo. El identificador es un indicio de navegación, nunca
autorización: GET valida JWT, tenant y pertenencia en FastAPI.

PushCoordinator añade destinos de oferta vinculados a una huella opaca de la
sesión y conserva el destino de arranque hasta la resolución de AuthGate. Un
cambio de token/clínica invalida ese destino. Se mantienen los streams y rutas
de citas anteriores. El primer plano muestra una acción Ver oferta y la
notificación local conserva destino/huella; su selección y arranque se procesan
mediante el callback del plugin. El transporte Firebase y el canal no se cambiaron.

El payload del servidor no incluye una identidad tenant firmada. El enlace se
vincula a la sesión local al recibirlo y se valida por API; no se considera el
payload una prueba de clínica o pertenencia. Si se requiere atribuir un mensaje
FCM retrasado a su clínica de origen antes de consultar, hará falta extender
el contrato del servidor. No se inventó ese campo en esta fase.

La funcionalidad completa puede usarse desde Mis ofertas aunque Firebase falle
o se deniegue el permiso push. No se afirma recepción física FCM: queda pendiente
comprobarlo en Android/iOS real. Las pruebas de payload/transporte usan dobles.

## Pruebas y ejecución

Comandos desde el repositorio móvil:

```powershell
flutter --version
flutter devices
flutter emulators
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
flutter test --no-pub test/features/lista_espera
flutter build apk --debug --no-pub --android-project-arg=kotlin.incremental=false
```

El primer APK falló en Kotlin por caché incremental con dependencias en C: y
proyecto en D:. Desactivar incremental solo para el comando permitió construir
`build/app/outputs/flutter-apk/app-debug.apk`. No se modificaron Gradle, firma
ni dependencias para resolverlo. El APK es un artefacto ignorado y no se incluye
en Git. Los avisos de KGP en flutter_tts/flutter_file_dialog, Java 8 y Android
SDK pertenecen al entorno/plugins existentes.

Las nuevas pruebas cubren modelos, campos opcionales e inválidos, HTTP/JWT,
paginación, errores, sesión/tenant, respuestas tardías, doble envío,
reconciliación de aceptación, cancelación/rechazo, pantallas, contador,
segundo plano y liberación de temporizadores, allowlist de ofertas y CU39.
Las regresiones incluyen citas, agenda, navegación, inicio, autenticación,
notificaciones, push coordinator, chatbot y sesión clínica, además del resto
de la suite. Se corrigió únicamente el fixture de fecha futura de una suite
de propuesta del chatbot, que tenía una fecha de noviembre ya vencida.

Resultados finales del 8 de diciembre de 2026 (America/La_Paz):

| Comprobación | Aprobadas | Fallidas | Omitidas |
| --- | ---: | ---: | ---: |
| Suite Flutter completa | 575 | 0 | 5 |
| Nuevas unitarias/widgets/notificaciones, incluidas arriba | 77 | 0 | 0 |
| Recorrido Flutter–FastAPI–PostgreSQL–Angular explícito | 1 | 0 | 0 |

Las cinco omisiones normales son cuatro capturas golden opt-in anteriores y
el recorrido HTTP real opt-in, que se ejecutó por separado con su bandera.
Análisis final: **No issues found**. APK debug: compilación exitosa con el
comando documentado. No hay una prueba de dispositivo físico ni de entrega
FCM dentro de esos resultados.

## Integración HTTP real y evidencias

`scripts/lista_espera_backend_local.py` es exclusivamente un adaptador de pruebas.
Bloquea conexiones externas y carga de .env. Usa PostgreSQL loopback 55439,
usuario sprint5_test, base desechable `si2_sprint5_test` y los SQL/fixture reales
de API. **Recrea el esquema public y mobile_tenant_b de esa base temporal**.
No usar contra otra base ni desplegarlo. El segundo tenant usa un esquema ORM
aislado dentro de esa misma base desechable.

Se mantienen JWT firmado, RBAC, consultas, transacciones, reservas,
notificaciones y aceptación reales. Se adapta la resolución SaaS de conexión
y se emiten tokens sintéticos de prueba: no se valida el login/aprovisionamiento
SaaS de producción ni Keystore físico con esta prueba de widgets.

Con el PostgreSQL temporal ya iniciado, ejecutar:

```powershell
# Terminal API local, desde móvil:
& '..\..\clinica-oftalmologica-api\venv\Scripts\python.exe' -B scripts/lista_espera_backend_local.py
# Otra terminal, desde web (sin modificar su repositorio):
node node_modules/@angular/cli/bin/ng.js serve --host 127.0.0.1 --port 4200
# Desde móvil:
flutter test --no-pub --dart-define=LISTA_ESPERA_HTTP_REAL=true --dart-define=API_URL=http://127.0.0.1:8000 --reporter expanded test/features/lista_espera/lista_espera_http_real_test.dart
```

Reiniciar el adaptador antes de repetir el recorrido, porque modifica datos
temporales. El test no se ejecuta por defecto y rechaza una API distinta a
127.0.0.1:8000. El comprobador Angular usa Playwright/Edge ya instalados en web
y bloquea orígenes externos.

Recorrido realizado con HTTP real desde Flutter WidgetTester:

1. Agendamiento confirma que no hay horarios.
2. Se abre el formulario, se eligen horas y se registra por POST.
3. Angular muestra la solicitud persistida.
4. El adaptador cancela una cita mediante el servicio real del backend.
5. Flutter consulta la oferta y la notificación persistida.
6. Se acepta desde el diálogo Flutter y aparece la cita creada.
7. Se comprueba idempotencia, Mis citas por API y el detalle de cita existente.
8. Angular muestra la reasignación y disponibilidad confirma el intervalo ocupado.
9. Otro paciente recibe 404; otro tenant tiene lista vacía y recibe 404 para la oferta.

Son widgets Flutter renderizados con HTTP/PostgreSQL reales, **no una ejecución
en emulador Android ni una entrega FCM real**. El almacenamiento y la emisión de
identidad de prueba no sustituyen una validación física del login/Keystore.

Evidencias reales en `docs/evidencias/`: sin disponibilidad, formulario,
solicitud activa, oferta/contador, aceptación, cita asignada y dos capturas
Angular del mismo recorrido. Se inspeccionaron las imágenes generadas.

## Archivos y coordinación

Nuevos:

```text
lib/features/lista_espera/controllers/lista_espera_controller.dart
lib/features/lista_espera/models/lista_espera_models.dart
lib/features/lista_espera/services/lista_espera_service.dart
lib/features/lista_espera/pages/registro_lista_espera_page.dart
lib/features/lista_espera/pages/mis_solicitudes_page.dart
lib/features/lista_espera/pages/oferta_cita_detalle_page.dart
lib/features/lista_espera/widgets/espera_ui.dart
lib/features/notificaciones/models/destino_oferta.dart
test/features/lista_espera/lista_espera_models_test.dart
test/features/lista_espera/lista_espera_service_test.dart
test/features/lista_espera/lista_espera_controller_test.dart
test/features/lista_espera/lista_espera_pages_test.dart
test/features/lista_espera/notificaciones_oferta_test.dart
test/features/lista_espera/lista_espera_http_real_test.dart
test/features/lista_espera/soporte_lista.dart
scripts/lista_espera_backend_local.py
scripts/validar_lista_espera_angular.cjs
docs/LISTA_ESPERA_MOBILE.md
docs/evidencias/*.png (8 capturas)
```

Compartidos modificados: `lib/main.dart`; `lib/features/home/pages/main_navigation_page.dart`;
`lib/features/citas/pages/{citas_page,agendar_cita_view}.dart`;
`lib/features/notificaciones/models/notificacion_models.dart`;
`lib/features/notificaciones/pages/notificaciones_page.dart`;
`lib/features/notificaciones/services/{push_transport,push_coordinator,local_push_notifications}.dart`;
`test/features/citas/citas_page_test.dart` y
`test/features/chatbot/propuesta_agendamiento_test.dart`.
Coordinar con Salet estas adiciones de navegación/CU39 y la fecha del fixture;
no se rediseñaron sus funcionalidades ni se cambiaron main/dev-salet.

API conserva `261dd06985e0f77e273e52ea836c6452bf771d05` y web conserva
`c2d07c25f33db592b05e839bd66d905d9020263a`. No se realizaron pushes,
pulls, despliegues ni cambios remotos. Stashes y respaldos permanecen intactos.

## Pendiente de pruebas integrales

- Android/iOS físicos: teclado, tamaños, accesibilidad, Keystore y restauración real.
- FCM real: foreground, selección en background y arranque en frío.
- Login y resolución de clínicas SaaS reales después de integrar y desplegar.
- Rechazo/siguiente candidato y expiración por runner en el recorrido móvil real:
  cubiertos por pruebas de backend previas y mocks Flutter, no ejecutados como
  recorrido visual real en esta fase.

La funcionalidad está preparada para esas pruebas integrales. No se inició la
segunda funcionalidad del Sprint 5.

Validación posterior (fase 5, 09/12/2026): rechazo, expiración con runner,
liberación y cancelaciones quedaron probados con clientes y PostgreSQL reales.
Consultar [el cierre integral](LISTA_ESPERA_VALIDACION_INTEGRAL.md) para resultados,
evidencias, demostración y pendientes físicos/de despliegue actualizados.
