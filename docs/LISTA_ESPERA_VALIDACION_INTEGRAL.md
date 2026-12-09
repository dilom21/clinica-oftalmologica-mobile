# Lista de espera — validación integral y cierre local

Fecha: **9 de diciembre de 2026**, America/La_Paz.

## Resultado

Desarrollo local cerrado: cinco recorridos esenciales aprobados, sin defectos
funcionales encontrados. Se añadieron pruebas y evidencia reproducible; el código
de aplicación de API, Angular y Flutter no cambió en esta fase. La segunda
funcionalidad del Sprint 5 no se inició.

| Estado | Alcance |
| --- | --- |
| Implementado | Backend v10, administración Angular y experiencia del paciente Flutter |
| Probado localmente | Rechazo/FIFO, expiración con runner, liberación, cancelación por paciente y administración, CU39, seguridad y consistencia |
| Pendiente de infraestructura | Android/iOS físico, entrega FCM real, login/almacenamiento nativos y resolución SaaS real |
| Pendiente de despliegue | Integración del equipo, migración por clínica y activación supervisada del procesador |

## Entorno y datos

Se reutilizó PostgreSQL temporal en `127.0.0.1:55439`, base desechable
`si2_sprint5_test`, FastAPI en 8000, Angular en 4200 y Flutter WidgetTester.
Todos los datos son sintéticos. La fecha de cita fue **11/12/2026, 09:00–09:30**.

| Actor | Usuario local | Paciente local | Operación |
| --- | ---: | ---: | --- |
| A | 30 | 103 | Propietario de la cita original, la cancela por API |
| B | 10 | 101 | Registra primero desde Flutter y recibe la primera oferta |
| C | 20 | 102 | Registra después desde Flutter y recibe la siguiente oferta |
| Administración | 1 | — | Consulta y cancela desde Angular con AMBAS |
| Solo lectura | 60 | — | Consulta; cancelación oculta y PATCH denegado |

Los IDs anteriores solo describen los fixtures. El paciente de lista de espera
se resuelve desde JWT; la app no envía paciente_id en esas operaciones.

La base usa las tablas base de los fixtures existentes y ejecuta los SQL reales
de push y lista de espera hasta `20261208000000`, perfil
`v10-sprint5-lista-espera`. Se verificaron los diez checksums del manifiesto y
los preflight/postflight. El nuevo SQL conserva SHA-256
`8f5a521b1544a9ddccf2990228ec2753ecc2c38d9b282a2b101f02b409531376`.

Se usaron JWT firmados de prueba y adaptación de resolución SaaS a la base
local. Para otra clínica se reutilizó el esquema sintético `mobile_tenant_b`.
Esto no valida el login SaaS desplegado, su registro real de conexiones ni el
Keystore físico. No se leyó .env para conexiones de pruebas y se bloquearon
orígenes externos. No se modificaron Supabase ni bases compartidas.

## Escenarios ejecutados

| Escenario | Solicitud B / C | Ofertas persistidas | Vacante final | Cita vigente |
| --- | --- | --- | --- | ---: |
| A: rechazo y siguiente candidato | ACTIVA / CUMPLIDA | RECHAZADA, ACEPTADA | ASIGNADA | 1, para C |
| B: expiración y runner | ACTIVA / CUMPLIDA | EXPIRADA, ACEPTADA | ASIGNADA | 1, para C |
| C: último candidato rechaza | ACTIVA / no existe | RECHAZADA | LIBERADA | 1, agendamiento convencional de A |
| D-paciente: cancela desde Flutter | CANCELADA / CUMPLIDA | CANCELADA, ACEPTADA | ASIGNADA | 1, para C |
| D-admin: cancela desde Angular | CANCELADA / CUMPLIDA | CANCELADA, ACEPTADA | ASIGNADA | 1, para C |

En todos los casos se registraron preferencias mediante el formulario Flutter,
se comprobaron solicitudes en Angular y se canceló la cita de A por el endpoint
real. Las respuestas de lista de espera no se simularon.

En A se comprobó FIFO por orden de solicitud, rechazo mediante diálogo Flutter,
continuidad de la solicitud B, oferta exclusiva a C, aceptación y consulta de
Mis citas. B recibió exactamente un intento para esa vacante, aunque permaneció
ACTIVA. Angular mostró las dos ofertas y la reasignación.

En B la vigencia se redujo a **un minuto solo en el proceso aislado**. Se esperó
el plazo real, sin cambiar relojes ni escribir EXPIRADA. Antes del runner la
oferta seguía PENDIENTE en PostgreSQL: el cliente no persiste expiraciones.
Después se ejecutó el CLI real en un proceso separado y la oferta pasó a
EXPIRADA, con nueva oferta para C. Un segundo proceso/ciclo verificó recuperación
sin duplicados. Ambos terminaron con código 0 y Firebase sin configurar.
Intentar aceptar la oferta vencida devolvió 409; C aceptó la nueva.

En C se verificó que el horario vuelve a CU09 después del rechazo del último
candidato. Se creó una cita convencional en ese mismo intervalo y se rechazó
una segunda reserva con 409. La vacante permaneció LIBERADA, sin bloqueo residual.

En D se probaron ambas cancelaciones confirmadas, cierre de la oferta asociada,
selección de C y rechazo 409 de la aceptación de la oferta cancelada. La variante
administrativa se ejecutó mediante el diálogo Angular, no mediante un sustituto
de la operación. C aceptó y quedó una sola cita definitiva.

## Persistencia y consistencia verificadas

Las consultas SQL directas quedaron guardadas en cinco archivos
`evidencias/integral/*-postgresql.json`. Incluyen solicitudes, ofertas, vacantes,
citas, eventos, notificaciones, entregas y bitácora, sin tokens.

| Escenario | Eventos de cita | Notificaciones de oferta | Filas de bitácora | Duplicados |
| --- | ---: | ---: | ---: | ---: |
| A | 3 | 2 | 13 | 0 |
| B | 3 | 2 | 12 | 0 |
| C | 3 | 1 | 9 | 0 |
| D-paciente | 3 | 2 | 13 | 0 |
| D-admin | 3 | 2 | 13 | 0 |

Se comprobaron unicidades de intento solicitud/vacante, reservas vigentes,
claves de evento y notificaciones. La notificación de cada oferta tuvo el
destinatario correcto, tipo ACTUALIZACION_OPERATIVA, oferta_id y clave
`oferta:{id}:generada`. Las entregas pendientes obsoletas quedaron OMITIDO con
`OFERTA_FINALIZADA`. Los dispositivos son sintéticos: no se intentó entrega FCM.

El agendamiento convencional fue rechazado con 409 mientras existía reserva
temporal y después de la reasignación. Se repitió aceptación sin crear otra cita,
evento ni notificación. La suite PostgreSQL comprobó transacciones y carreras
entre reservas, aceptación, expiración y procesadores, además de restricciones
v10 y preflight/verificación completos.

## Seguridad, notificaciones e interfaces

Diez verificaciones HTTP reales adicionales comprobaron: dos ofertas ajenas
(404), cancelación ajena (404), LECTURA sin ESCRITURA (403), administrador que
intenta aceptar por el paciente (403), paciente que consulta administración
(403), oferta de otra clínica (404), JWT inválido (401), lista vacía en la otra
clínica y aceptación idempotente sin duplicados. Detalle en
`evidencias/integral/seguridad-http.json`.

CU39 se probó con bandeja real. Una notificación cargada antes de la cancelación
administrativa abrió el detalle CANCELADA por API y no presentó Aceptar. Al
refrescar la bandeja, la notificación finalizada desapareció, conforme al filtro
real `cancelada_en IS NULL`. Mis ofertas funcionó sin inicializar Firebase.
Las regresiones focalizadas cubrieron cambios de sesión, respuestas tardías,
payload inválido, navegación push, estado de clínica y recursos de widgets.

Angular se comprobó con Edge/Playwright: solicitudes, ofertas, reasignaciones,
seis indicadores contrastados con PostgreSQL, filtro de fecha, tamaño de página,
cancelación, actualización y ancho de 390 px sin desbordamiento de documento.
Flutter se comprobó renderizando formularios, solicitudes, ofertas, contador,
rechazo, aceptación y CU39 con HTTP real. Son widgets reales renderizados en
WidgetTester, no una ejecución en Android físico.

## Resultados de esta fase

| Comprobación focalizada | Aprobadas | Fallidas finales | Omitidas |
| --- | ---: | ---: | ---: |
| Backend: reglas y contratos HTTP | 36 | 0 | 0 |
| PostgreSQL real: concurrencia, restricciones y SQL | 12 | 0 | 0 |
| Flutter: controlador, notificaciones y sesión | 34 | 0 | 0 |
| Recorridos Flutter–FastAPI–PostgreSQL–Angular | 5 | 0 | 0 |
| Verificaciones HTTP reales adicionales | 10 | 0 | 0 |

`flutter analyze --no-pub`: **No issues found**. Python de los adaptadores y
sintaxis del comprobador Node verificadas. No se repitieron las suites generales
ni builds de aplicación: sus fuentes permanecen intactas y los nuevos tests
Flutter sí se compilaron y ejecutaron. Los builds y las suites generales de las
fases anteriores conservan su alcance documentado.

No se detectaron defectos funcionales. Se corrigieron dos condiciones del ensayo:

- La primera expectativa de CU39 buscaba una notificación ya excluida por el
  backend. Se verificó correctamente la selección obsoleta desde una bandeja
  cargada antes de cancelar y la ausencia después del refresco.
- La suite PostgreSQL histórica espera un esquema public por base tenant.
  El esquema adicional mobile_tenant_b, exclusivo de pruebas, provocó errores
  de postflight. Se retiró ese esquema sintético y las 12 pruebas pasaron. No se
  modificó SQL histórico ni se relajaron validaciones de migración.

## Evidencias

Hay **37 PNG reales**, cinco snapshots SQL, el resultado del runner y el informe
de seguridad. El resumen verificable está en
[`evidencias/integral/resultados.json`](evidencias/integral/resultados.json).
Ejemplos inspeccionados:

- [Rechazo desde Flutter](evidencias/integral/A-flutter-rechazo.png).
- [Oferta expirada por runner](evidencias/integral/B-flutter-expirada-runner.png).
- [Aceptación del siguiente candidato](evidencias/integral/B-flutter-aceptacion-siguiente.png).
- [Cancelación desde Angular](evidencias/integral/D-admin-angular-cancelar.png).
- [CU39 y oferta cancelada](evidencias/integral/D-admin-flutter-cu39-oferta-obsoleta.png).

## Reproducción local

Solo en el PostgreSQL desechable ya preparado de las fases anteriores. El
adaptador recrea public y mobile_tenant_b; cada escenario limpia únicamente
tablas sintéticas de esa base. No ejecutar en paralelo con otros ensayos que
usen `si2_sprint5_test`.

```powershell
# Desde móvil, primera terminal:
& '..\..\clinica-oftalmologica-api\venv\Scripts\python.exe' -B scripts/lista_espera_validacion_local.py
# Desde web, segunda terminal:
node node_modules/@angular/cli/bin/ng.js serve --host 127.0.0.1 --port 4200
# Desde móvil, tercera terminal (los cinco escenarios en orden):
flutter test --no-pub --dart-define=LISTA_ESPERA_CIERRE_REAL=true --dart-define=API_URL=http://127.0.0.1:8000 --reporter expanded test/features/lista_espera/lista_espera_cierre_integral_test.dart
& '..\..\clinica-oftalmologica-api\venv\Scripts\python.exe' -B scripts/lista_espera_seguridad_local.py
```

El script runner local importa y ejecuta `lista_espera_runner.main` con `--once`,
adaptando solamente FuenteSesionesControlPlane a la conexión local. Cada
invocación crea otro proceso. La vigencia productiva predeterminada de 15 minutos
no cambia. Los cinco nuevos tests son opt-in y se omiten sin la bandera.

Después de guardar evidencias, detener API/Angular. Para repetir la suite
PostgreSQL, retirar primero SOLO el esquema sintético de segunda clínica:

```powershell
& 'D:\PostgreSQL\bin\psql.exe' -h 127.0.0.1 -p 55439 -U sprint5_test -d si2_sprint5_test -v ON_ERROR_STOP=1 -c 'DROP SCHEMA IF EXISTS mobile_tenant_b CASCADE'
# Desde API:
& venv/Scripts/python.exe -B scripts/run_backend_tests.py -q tests/test_lista_espera.py tests/test_lista_espera_api.py
$env:LISTA_ESPERA_TEST_ALLOW='1'
$env:LISTA_ESPERA_TEST_DATABASE_URL='postgresql+psycopg://sprint5_test@127.0.0.1:55439/si2_sprint5_test'
& venv/Scripts/python.exe -B scripts/run_backend_tests.py -q tests/test_lista_espera_postgres.py
```

La limpieza se ejecutó tras comprobar `current_database()`. No se eliminaron
bases o archivos ajenos. API/Angular y el PostgreSQL temporal se detienen al
cerrar esta fase, conservando estas evidencias.

## Guía breve de demostración

| Usuario | Pantalla / acción | Resultado que debe mostrarse | Automatismo que explicar |
| --- | --- | --- | --- |
| B | Flutter: Ingresar a lista de espera, médico 1, fecha del fixture, 09:00–09:30 | Solicitud registrada | El paciente procede del JWT |
| C | Flutter: mismo formulario después de B | Segunda solicitud activa | FIFO por fecha/id y compatibilidad |
| Administración | Angular: Solicitudes | Ambas solicitudes y métricas | Los filtros/páginas se resuelven en servidor |
| A | Cancelar su cita existente mediante su cliente/API | Oferta exclusiva para B | Vacante y oferta se crean en la misma operación |
| B | Flutter: Mis ofertas → Rechazar → Confirmar | RECHAZADA, solicitud aún ACTIVA | Se ofrece a C sin volver a ofrecer a B la misma vacante |
| C | Flutter: Mis ofertas → Aceptar → Confirmar | Cita asignada y consulta de Mis citas | El backend crea una sola cita; no se agenda otra desde Flutter |
| Administración | Angular: Ofertas y Reasignaciones | Historial y cita recuperada | Vacante ASIGNADA e intervalo ocupado |
| B / procesador | Alternativa B: dejar vencer; ejecutar runner | EXPIRADA y nueva oferta a C | El contador no persiste el vencimiento; lo hace el procesador |
| Último candidato | Alternativa C: rechazar | Horario disponible para reserva convencional | Sin candidatos, la vacante se libera |
| Paciente / administración | Alternativa D: cancelar solicitud activa | Oferta CANCELADA y nueva oferta al siguiente | CU39 revalida el detalle y no permite aceptar lo cancelado |

En la defensa, usar exclusivamente el entorno sintético. El adaptador reinicia
los datos al comenzar cada escenario; no presentar sus tokens como login SaaS.

## Coordinación con Salet y activación posterior

| Área compartida | Acuerdo necesario |
| --- | --- |
| Manifiesto y v10 | Mantener orden/checksums, baseline por versión y preflight/postflight |
| Aprovisionamiento | Nuevas clínicas completas a v10, ledger coherente; rechazar instalaciones parciales |
| RBAC | Gestionar lista de espera en Agenda y Citas; LECTURA/ESCRITURA/AMBAS |
| Servicios/estados de citas | Mantener cancelación/reprogramación atómica, reserva temporal, locks y estado EN_ESPERA existente |
| Angular | Ruta /lista-espera, guard y mapeo de navegación dinámico |
| Flutter | Acceso en Citas, invalidación de Mis citas y detalle existente |
| Notificaciones | oferta_id/allowlist, destinatario, clave idempotente y cierre de entregas obsoletas |
| Worker/runner | Fuente de conexiones SaaS, configuración idéntica y supervisión de reinicio |

Pasos posteriores, **no ejecutados**:

1. Integrar y revisar los commits con Salet, resolver la coordinación de los
   archivos compartidos y ensayar primero en staging con backup autorizado.
2. Revisar `scripts/saas/migrate_active_tenants.py --plan`. Aplicar solo un plan
   aprobado con su hash exacto y la bandera existente
   `CU31_TENANT_MIGRATIONS_ALLOW=1`; verificar ledger/v10 y permisos del rol DB.
   Las tablas no admiten acceso público; FastAPI necesita el rol DB autorizado.
3. Desplegar API/clientes compatibles y verificar consultas con los roles reales.
   Mantener APP_TIMEZONE y horizonte de fechas idénticos entre procesos.
4. Activar un servicio supervisado independiente de Firebase con el mismo entorno
   y acceso al Control Plane que API:

   ```powershell
   python -m app.modules.gestion_agenda_citas.lista_espera_runner --empresa CODIGO_CLINICA --once
   python -m app.modules.gestion_agenda_citas.lista_espera_runner --todas --intervalo 60
   ```

   Primero comprobar un ciclo; después supervisar el proceso periódico y su
   reinicio/SIGTERM. Conservar el plazo normal de 15 minutos. El worker FCM
   también puede ejecutar la etapa: coordinar su operación y observar los locks
   e idempotencia, sin asumir que Firebase es requisito para expirar ofertas.
5. Probar Android/iOS físico, Keystore, FCM foreground/background/cold start,
   restauración y cambio real de clínica. Solo marcar entrega FCM aprobada tras
   recibir un mensaje real en el dispositivo. Monitorizar ciclos y estados sin
   registrar tokens ni información clínica.
6. Repetir en staging A–D y el acceso por roles antes de autorizar producción.

## Commits y cierre

Implementación conservada: API `261dd06985e0f77e273e52ea836c6452bf771d05`,
web `c2d07c25f33db592b05e839bd66d905d9020263a`, móvil
`514be9ec0bf9dd3b3bda7cffed1cabd2b9c0fadf`.
Esta fase añade únicamente pruebas/adaptadores, este documento y evidencias en
el repositorio móvil, con mensaje `test(sprint5): validar cierre integral de lista de espera`.
El hash resultante se registra en el informe final; no se crea un fix de código
de aplicación al no haberse encontrado un defecto funcional.

Se preservan dev-jerez, main, dev-salet, respaldos y stashes. No hubo pull, push,
force push, despliegue o migración remota. Puede cerrarse el desarrollo local
y comenzar mediciones oftalmológicas en el siguiente prompt, manteniendo
pendientes las validaciones de infraestructura/despliegue descritas.
