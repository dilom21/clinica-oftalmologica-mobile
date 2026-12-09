# Cierre integral local de mediciones y preparación de integración

Fecha de verificación: 9 de diciembre de 2026, America/La_Paz.

## Resultado y alcance

Las dos funcionalidades de Miguel quedan cerradas en desarrollo local.
Mediciones cuenta con recorrido coordinado de acciones profesionales reales
en Angular y lectura Flutter sobre el mismo FastAPI y las mismas bases
PostgreSQL sintéticas. Lista de espera conserva su cierre integral previo
y pasó la regresión focalizada de esta fase.

| Estado | Resultado |
| --- | --- |
| Implementado | Lista de espera, mediciones API, Angular y Flutter |
| Probado localmente | Recorrido A–F de mediciones, seguridad y regresión de lista de espera |
| Pendiente físico | Android rechazó instalar el APK con INSTALL_FAILED_USER_RESTRICTED; no se ejecutó la app física |
| Pendiente staging | Catálogo real RBAC, login/resolución SaaS y rol DB desplegado |
| Pendiente integración | Revisión con Salet y orden/versiones de migraciones |
| Pendiente despliegue | Migraciones por clínica, API/clientes, runner y humo |

## Entorno y autenticación

Se reutilizó el clúster desechable .angular/mediciones-pg del repositorio web,
en 127.0.0.1:55439. El adaptador usa las bases sintéticas
si2_sprint5_mediciones_a_test y si2_sprint5_mediciones_b_test del fixture existente.
Se aplica v10 y el migrador real lleva las bases a v11. API escucha en
127.0.0.1:8000 y Angular en 127.0.0.1:4200.

WidgetTester ejecutó el servicio y las pantallas Flutter con sockets HTTP
reales. Playwright/Edge ejecutó las operaciones profesionales desde formularios
y diálogos. El catálogo público de empresas de Angular se respondió con el
fixture sintético. La resolución de conexiones SaaS se adaptó a las bases
locales. Los JWT de prueba tienen firma real; este ensayo no valida login SaaS
desplegado, FCM ni almacenamiento seguro de un teléfono.

Paciente propietario 101, usuario 10; otro paciente 102, usuario 20.
Oftalmólogo 1, usuario 2, es responsable de consultas 1 y 2. El oftalmólogo 2,
usuario 40, tiene ámbito asistencial con el paciente mediante otra consulta.
Administración es usuario 1 y recepción usuario 50. Todos son sintéticos.

## Escenarios ejecutados y PostgreSQL

| Escenario | Acción Angular | Comprobación Flutter/SQL |
| --- | --- | --- |
| A | Acceso desde CU13, consulta propia, lote de seis mediciones | Lista y consulta móvil vacías por privacidad; seis filas persistidas |
| B | Publicación explícita de las seis filas | Seis visibles, observaciones profesionales excluidas |
| C | Segunda consulta con cuatro registros y fecha distinta, publicación y evolución profesional | Diez resultados visibles, series OD/OI y contextos del servidor |
| D | Corrección de PIO OD publicada de 15.50 a 17.125, motivo e historial de versiones | Versión anterior REEMPLAZADA, nueva VIGENTE privada; nueve resultados visibles |
| D, nueva publicación | Autorizar expresamente 17.125 | Únicamente la nueva versión autorizada vuelve a aparecer |
| E | Revocar 17.125 | Desaparece del detalle/lista; PIO OD pierde el punto anterior y conserva el último de la segunda consulta |
| F | Lectura y mutación según permisos/ámbito y cambio de identidad | Accesos denegados o colecciones vacías conforme al actor |

El lote inicial incluyó PIO OD 15.50 y OI 16.25, Snellen OD 20/40,
agudeza cualitativa OI CONTAR_DEDOS, refracción OD esfera -1.250/cilindro
-0.500/eje 90 y refracción parcial OI esfera 0. La segunda consulta incluyó
PIO OD 14.75/OI 16.00, Snellen OD 20/20 y refracción OD esfera -1.000,
cilindro -0.500/eje 100.

La captura se realizó con fechas clínicas distintas y valores conservados
como cadenas. Para agudeza se verificaron los valores derivados 0.30103 y
0.00000 devueltos por FastAPI. El cualitativo no produjo un punto numérico.
La esfera cero no completó cilindro ni eje ausentes. EJE devolvió historial
tabular. Cada panel mantuvo ojo, método, condición, formato, distancia y
convención del servidor. No se generaron diagnósticos.

Se guardaron seis snapshots SQL completos, incluyendo mediciones, operaciones,
relaciones de idempotencia y bitácora. Conservan original, nueva versión,
serie_version_id, revisión, autor, motivo, autorización y fecha. Los estados
y valores anteriores permanecen en PostgreSQL. El recuento SQL de cadenas con
más de una versión vigente fue cero. Las restricciones de unicidad/atomicidad
y concurrencia se verifican adicionalmente en la suite PostgreSQL reutilizada.

## Corrección encontrada

La pantalla profesional dependía de AgendaService para reconocer la consulta
propia. El médico podía tener permisos clínicos válidos y quedar bloqueado por
carecer del permiso de agenda. Se retiró esa dependencia.

Los GET clínicos de consulta ahora incluyen es_consulta_propia. El servidor
lo calcula desde el usuario/rol activos y el perfil activo del oftalmólogo
responsable. Angular lo combina con el permiso de mediciones. Cada escritura
continúa validándose íntegramente por los servicios del backend.

El adaptador retiró al rol sintético el permiso de consultar agenda antes del
recorrido. Registro, corrección y publicación funcionaron sin él.
Se agregó regresión para el contexto propio y se conservó el caso ajeno.

Commits de corrección:
- API: 4e7e62098910a1d9bb1f5becf961fa315c75d2cb.
- Angular: 2be485eb935ff972fa583a3e6815895a470d42be.

No fue necesario modificar el código funcional de Flutter en esta fase.

## Seguridad y revalidación

El script de seguridad realizó doce comprobaciones HTTP reales. Administración
y recepción recibieron 403. El profesional con ámbito obtuvo 200 y sin ámbito
404. La corrección ajena recibió 404. JWT inválido recibió 401; otra consulta
del paciente recibió 404. Otro paciente y otro tenant recibieron lista vacía.

Un cambio temporal del permiso del rol sintético a LECTURA conservó la consulta
y denegó la publicación con 403. El permiso se restauró al terminar la prueba.
Los resultados del paciente excluyeron las observaciones profesionales.

Flutter retiró el resultado revocado al reanudar desde segundo plano y tras
la actualización periódica con la ruta visible. El cambio de sesión limpió
la pantalla. La regresión existente cubrió respuestas tardías y pérdida de
revalidación. Se conserva la limitación de un dispositivo sin conexión: solo
puede conocer la revocación al volver a consultar.

## Pruebas de esta fase

| Ejecución focalizada | Aprobadas | Fallidas finales | Omitidas |
| --- | ---: | ---: | ---: |
| CU13/CU15/CU18/CU25 tras la corrección API | 147 | 0 | 0 |
| PostgreSQL y contratos de mediciones reutilizados | 8 | 0 | 0 |
| Lista de espera API/reglas/PostgreSQL | 48 | 0 | 0 |
| Angular mediciones/CU13/lista de espera | 95 | 0 | 0 |
| Flutter mediciones/CU25/sesión/notificaciones/lista de espera | 119 | 0 | 6 |
| Recorrido coordinado Angular–Flutter con HTTP real | 1 | 0 | 0 |
| Seguridad HTTP adicional | 12 | 0 | 0 |

Los conteos de suites se superponen. No se suman como pruebas distintas.
Las seis omisiones Flutter corresponden a los opt-in anteriores de lista de
espera. El recorrido nuevo también es opt-in y se ejecutó explícitamente.
No se repitieron las suites generales anteriores.

Flutter analyze quedó sin incidencias al finalizar. El build Angular pasó.
Se compiló un APK debug para la entrada de prueba física usando el argumento
Kotlin existente. La instalación en el Android M2101K6G/API 33 fue rechazada
con INSTALL_FAILED_USER_RESTRICTED: Install canceled by user. No se forzó ni
se eludió la restricción. La prueba física de navegación y gráficas queda pendiente.

Los primeros ensayos ajustaron selectores de CU13 y esperas de Playwright:
la siguiente publicación ahora espera la actualización de la tabla anterior.
Una ejecución PostgreSQL encontró las bases ocupadas por el adaptador. Se
cerró el adaptador, se retiraron sus bases sintéticas y se repitió la suite.
Estas condiciones de ensayo no se contabilizan como fallos finales aprobados.

## Evidencias y reproducción

[Capturas y snapshots](evidencias/mediciones-integral) contiene capturas reales
Angular, renders WidgetTester y snapshots por etapa. resultado.json y
seguridad.json registran los resultados sin tokens. No son capturas Android.

Desde web, iniciar el servidor Angular existente:

```powershell
node node_modules/@angular/cli/bin/ng.js serve --host 127.0.0.1 --port 4200
```

Con PostgreSQL local ya preparado, desde móvil:

```powershell
& '..\..\clinica-oftalmologica-api\venv\Scripts\python.exe' -B scripts/mediciones_integral_backend.py
flutter test --no-pub --dart-define=MEDICIONES_INTEGRAL_REAL=true --dart-define=API_URL=http://127.0.0.1:8000 test/features/mediciones_oftalmologicas/mediciones_integral_test.dart
& '..\..\clinica-oftalmologica-api\venv\Scripts\python.exe' -B scripts/mediciones_integral_seguridad.py
```

El ensayo requiere bases sintéticas nuevas. No ejecutar la suite PostgreSQL de
mediciones simultáneamente con el adaptador, porque usan los mismos nombres.
Detener solamente los procesos propios y conservar las evidencias.

## Inventario para Salet

[Inventario completo por repositorio](INVENTARIO_INTEGRACION_SPRINT5.json)
enumera commits, autores y archivos nuevos/modificados desde el origin/main
local utilizado como base integrada del Sprint 4. main local quedó conservado
y puede apuntar a un commit anterior; no se utiliza como comparación de cambios
propios. No se hizo fetch, merge ni inspección remota nueva.

| Repositorio | Base integrada disponible en origin/main |
| --- | --- |
| API | 50f84118535c0003c8d0f3abd1f423c18322ac33 |
| Angular | 2151080590bc5c18b72e6d8df24d502049f65786 |
| Flutter | 5cae49b48f8d7d5ce7721467fe12207b6d875026 |

| Área compartida | Archivos sensibles a coordinar | Posible conflicto |
| --- | --- | --- |
| API, esquema | manifest.json, tenant_migrator.py, preflight/verify y versiones v10/v11 | Orden, versión y baseline de migraciones |
| API, ciclo SaaS | scripts/saas/provision_tenant.py, restore_runner.py | Marcadores, ledger y verificación de esquema |
| API, permisos | catálogo funcion/rol_funcion y dependencias clínicas | Nombres y concesiones explícitas |
| API, clínica | modelos y router clínico, CU25, schema de consulta | Nuevas relaciones y es_consulta_propia |
| API, agenda/push | servicios de citas, eventos, notificaciones, worker y runner | Transacciones y procesamiento operativo |
| Angular | app.routes.ts, NavegacionService, menú y guards | Rutas y permisos |
| Angular, CU13 | tarjeta y página de historial, modelo CU15 | Enlaces y contexto clínico |
| Flutter | navegación principal, Inicio, Citas y lista de espera | Accesos y restauración de sesión |
| Flutter, CU25 | información clínica y detalle de consulta | Enlaces a resultados y revalidación |
| Flutter, push/sesión | notificaciones, TokenStorage, SesionClinica | Aislamiento y navegación pendiente |

Son puntos de coordinación, no conflictos demostrados. Las referencias Salet
disponibles localmente corresponden a las bases indicadas; falta revisar sus
cambios actuales durante la siguiente fase. No se asignan números definitivos
de nuevos casos de uso.

## Guía de demostración de ambas funcionalidades

| Actor | Pantalla y acción | Resultado y automatismo |
| --- | --- | --- |
| Pacientes B/C | Flutter, Lista de espera, registrar preferencias en orden | Solicitudes compatibles conservan FIFO |
| Paciente A | Cancelar cita original | Backend crea vacante y oferta exclusiva para B |
| Paciente B | Mis ofertas, rechazar | Se registra rechazo y oferta automática para C |
| Paciente C | Aceptar | Una cita definitiva y vacante asignada |
| Administración | Angular, Lista de espera | Historial de ofertas y reasignaciones; expiración por runner |
| Oftalmólogo | Angular, CU13, consulta propia, Mediciones | Registrar lote OD/OI; queda privado |
| Paciente | Flutter, Mi información clínica, Mis mediciones | Los privados todavía no aparecen |
| Oftalmólogo | Autorizar desde Angular | Paciente ve únicamente los resultados publicados |
| Ambos | Evolución oftalmológica/visual | Mismos valores y contextos comparables |
| Oftalmólogo | Corregir y consultar versiones | Original conservado y nueva versión privada |
| Oftalmólogo | Publicar nueva versión y luego revocar | Flutter refleja cada estado al revalidar |

Usar exclusivamente las bases sintéticas. Explicar que el procesador persiste
la expiración y que la interpretación clínica corresponde al profesional.

## Preparación de despliegue, sin ejecución remota

1. Respaldar bases clínicas y Control Plane, registrar versión/ledger y ensayar
   recuperación en staging. Coordinar primero migraciones de Salet.
2. Validar el plan del migrador por clínica. El manifiesto local es
   v11-sprint5-mediciones-oftalmologicas con once migraciones regulares.
   v10 depende de agenda y notificaciones; v11 requiere el módulo clínico
   completo y baseline coherente. No fijar todavía la versión integrada final.
3. Revisar el plan y aplicar después con su hash exacto y la autorización
   CU31_TENANT_MIGRATIONS_ALLOW existente. Ejecutar preflight/postflight y
   verificar ledger antes de marcar la clínica con la nueva versión.
4. Verificar propietario/rol DB de FastAPI y aislamiento de Data API. Registrar
   funciones de lista de espera y mediciones. Conceder permisos clínicos al
   oftalmólogo por política explícita. Administrar la clínica no concede acceso
   médico automáticamente.
5. Desplegar API compatible antes de los clientes. Verificar JWT tenant firmado,
   suscripción, usuario/rol/perfil activos y resolución SaaS con cuentas reales
   autorizadas para staging.
6. Activar y supervisar el runner de espera. Un ciclo inicial puede ejecutarse con
   python -m app.modules.gestion_agenda_citas.lista_espera_runner --empresa CODIGO --once.
   Para el servicio periódico usar --todas --intervalo 60.
7. Mantener la vigencia productiva de ofertas de 15 minutos y la misma zona
   horaria entre procesos. Mediciones no añade variables de entorno nuevas.
   API_URL de Flutter y environment de Angular deben apuntar al entorno
   autorizado. Las banderas MEDICIONES_INTEGRAL_REAL son solo de pruebas.
8. FCM requiere su proyecto/cuenta autorizados y configuración de clientes para
   notificaciones. El runner de expiraciones puede funcionar sin Firebase.
   Probar entrega física y navegación antes de declararlas aprobadas.
9. Humo por clínica: registro/consulta clínica, lote privado, publicación,
   evolución, corrección/revocación, CU25 narrativo y oferta de lista de espera.
   Comprobar otro paciente y tenant.
10. Ante un problema, detener el procesador y las escrituras afectadas, conservar
    evidencias y recuperar desde respaldo verificado o una corrección
    compatible. No eliminar silenciosamente registros clínicos ni alterar los
    checksums históricos para retroceder una versión.

## Cierre Git

Las ramas dev-jerez contienen los cambios legítimos y los commits de corrección.
El commit móvil de cierre añade únicamente pruebas, adaptadores, inventario,
documentación y evidencias. El inventario registra su padre para evitar un hash
autorreferencial; el informe final registra el hash del cierre. Respaldos,
stashes, main y dev-salet se conservan. No se hicieron pushes, force pushes,
merges, despliegues ni cambios en Supabase.
