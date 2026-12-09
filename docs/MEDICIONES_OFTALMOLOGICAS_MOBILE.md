# Mediciones oftalmológicas del paciente

La implementación añade lectura de resultados publicados dentro de CU25.
Los contratos corresponden al backend bbe2b7eda5936a26b359120e7903e71c3684d267
y la interfaz profesional c7d80e53960fbcbb95c42d8bc974522b29b71138.

## Estructura y navegación

La carpeta lib/features/mediciones_oftalmologicas contiene modelos, servicio,
pantalla y gráfica. MisMedicionesPage reutiliza una pantalla configurable para
historial general, consulta concreta y evolución. La configuración evita
duplicar estado, filtros y política de revalidación.

Información clínica ofrece Mis mediciones y Mi evolución visual. El detalle de
consulta ofrece Mediciones oftalmológicas. Cada tarjeta permite recuperar la
consulta de origen mediante InformacionClinicaService, que valida de nuevo CU25
antes de navegar. Los resultados narrativos mantienen sus componentes actuales.

Las interfaces usan SafeArea, ListView, RefreshIndicator, tarjetas y formularios
Flutter. OD significa ojo derecho, OI ojo izquierdo y D dioptrías. Se presentan
los valores originales, fecha, método, condición, convención y observaciones
autorizadas. Los componentes de refracción ausentes usan un guion. La aplicación
mantiene las opciones existentes de navegación inferior.

## Contratos

| Endpoint GET bajo /historial-clinico | Uso |
| --- | --- |
| /mis-mediciones | Historial autorizado con page/page_size |
| /mi-informacion/consultas/{id}/mediciones | Resultados autorizados de consulta propia |
| /mi-evolucion-visual | Series y registros no graficables |

MedicionesService utiliza ApiConfig, http.Client y TokenStorage. La identidad
corresponde a la misma sesión segura que alimenta SesionClinica. Los filtros
admiten tipo, ojo, método, condición, formato, distancia, convención y fechas.
La pantalla expone tipo, ojo, método, condición y rango de fechas. Los demás
contextos se conservan en los paneles separados que devuelve FastAPI.
La paginación es de servidor con 20 elementos por página.

Los modelos solo retienen campos del esquema móvil. Los valores decimales se
conservan como cadenas. La conversión a double se limita a coordenadas gráficas.
El valor Snellen se presenta como original y logMAR procede del servidor.
Los resultados cualitativos conservan su denominación. El modelo no interpreta
signos, cambios numéricos ni rangos como diagnósticos.

El servicio envía JWT, timeout de 20 segundos y encabezados de lectura.
Gestiona 401, 403, 404, 422 y 503 y errores de conexión. Compara el token al
comenzar y terminar cada respuesta para rechazar sesiones anteriores.
No envía paciente_id ni dispone de operaciones de escritura.

## Evolución

CustomPainter dibuja puntos sobre fechas reales, con ejes, unidades y colores
OD azul/OI violeta. Cada serie del servidor se muestra en su propio panel.
Los puntos pueden seleccionarse al tocar la gráfica o su registro textual.
La lista equivalente muestra original, fecha, valor gráfico y consulta.
Los resúmenes usan ultimo y anterior de FastAPI, dentro de su propio contexto.
Las fechas repetidas conservan sus registros en la lista aunque compartan
coordenadas. La escala permite valores negativos, iguales y un único punto.
No hay líneas de interpolación.

EJE se presenta en el historial sin punto gráfico. Los cualitativos, métodos
desconocidos y otros registros no comparables conservan el motivo informado.
El truncamiento muestra el límite de la API y solicita reducir el rango.
La pantalla incluye la aclaración de interpretación junto con el oftalmólogo.

## Revalidación y sesión

Al abrir, actualizar, volver del detalle de origen o reanudar la app se consulta
la API. Mientras la vista está visible y en primer plano se actualiza cada
30 segundos. Un temporizador revisa la identidad de sesión cada dos segundos.
No hace polling HTTP cuando la ruta está cubierta o la app está en segundo plano.

Cada actualización retira primero el estado clínico anterior. Un error de
revalidación presenta error y reintento, sin conservar resultados como vigentes.
Al cambiar token se limpian resultados, gráficas y filtros, y se requiere volver
a abrir la pantalla. Las respuestas pendientes se descartan por generación e
identidad. No se implementa almacenamiento clínico persistente ni acceso offline.

La revocación se observa en la próxima respuesta válida. Un dispositivo sin
conexión no recibe una revocación instantánea. La pantalla deja de presentar el
estado anterior durante la revalidación.

## Pruebas y evidencia

Se añadieron 16 pruebas de modelos, HTTP simulado y widgets, más un recorrido
opt-in con HTTP y PostgreSQL reales. Las pruebas unitarias cubren precisión,
Snellen, cualitativos, refracción parcial, cero/null, errores HTTP, filtros,
paginación, respuesta tardía, coordenadas, revocación y errores de revalidación.

El recorrido HTTP real comprobó privado → publicado → corregido privado →
publicado → revocado. Incluyó dos consultas, Snellen 20/40, 20/20 y 6/12,
cualitativos, refracción parcial cero, cilindro negativo, PIO decimal y eje
tabular. Comprobó otro paciente y otra base tenant. Los resultados y el snapshot
SQL se guardaron en evidencias/mediciones/http-resultados.json.

Las tres capturas de esa carpeta provienen de WidgetTester con HTTP real.
Son renders de widgets con fuentes locales, sin ejecución Android/iOS física.
Muestran historial autorizado, evolución por contexto y estado tras revocación.

Esta fase usó las operaciones profesionales por HTTP para preparar y modificar
los registros sintéticos. La navegación visual profesional desde Angular fue
comprobada en la fase anterior. El recorrido simultáneo completo Angular →
Flutter queda para la validación integral final. Lo mismo aplica a la revisión
visual del detalle de consulta y de todos los tipos en pantallas físicas.

El fixture reutilizado crea dos bases PostgreSQL independientes y aplica v11.
La autenticación usa JWT firmados sintéticos y resolución tenant adaptada.
No constituye una prueba del login SaaS desplegado ni del Keystore físico.

La regresión CU25 requirió desplazar la tarjeta y esperar el fin de la
animación antes del toque, porque los nuevos accesos modificaron el espacio
visible. Las verificaciones de contenido se conservaron.

## Comandos

Desde el repositorio móvil:

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub --android-project-arg=kotlin.incremental=false
```

Para la prueba HTTP, iniciar el clúster desechable existente y el adaptador web
scripts/mediciones_backend_local.py desde el repositorio web. El puerto local es
55439 y el usuario sintético es sprint5_test. Ejecutar el ensayo sobre bases recién
preparadas; su fixture rechaza reutilizar bases preexistentes.

```powershell
flutter test --no-pub --dart-define=MEDICIONES_HTTP_REAL=true --dart-define=API_URL=http://127.0.0.1:8000 test/features/mediciones_oftalmologicas/mediciones_http_real_test.dart
```

El opt-in se omite en la suite normal. Hay diez omisiones anteriores a este
bloque: las cinco iniciales y cinco escenarios integrales opt-in del cierre
de lista de espera. Este bloque añade una omisión opt-in. La prueba nueva
se ejecutó además habilitada y pasó contra PostgreSQL.

Se debe coordinar con Salet la edición de Información clínica y el detalle de
consulta. Los cambios no incorporan seguimiento de tratamientos o turnos QR.
API y Angular conservan sus commits iniciales. El APK y las cachés quedan
excluidos de Git.

## Resultado final de esta fase

- flutter analyze --no-pub final, sin incidencias.
- flutter test --no-pub final, 591 aprobadas, cero fallidas y 11 omitidas.
- Recorrido opt-in HTTP con PostgreSQL, una prueba aprobada y cero fallidas.
- APK debug final compilado con Kotlin incremental desactivado mediante argumento.
- Regresión completa incluye CU25, citas, sesión, notificaciones y lista de espera.
- Servicios temporales detenidos y bases sintéticas del ensayo eliminadas.
