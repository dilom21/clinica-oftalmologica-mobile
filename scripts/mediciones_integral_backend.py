"""Únicamente bases PostgreSQL sintéticas del fixture de mediciones."""
from pathlib import Path
import json
import runpy

WEB = Path(__file__).resolve().parents[3] / "clinica-oftalmologica-web"
env = runpy.run_path(str(WEB / "scripts/mediciones_backend_local.py"), run_name="adaptador_integral")
app, engines, fixture = env["app"], env["engines"], env["fixture"]
from sqlalchemy import text
# El médico conserva sus permisos clínicos y pierde el permiso accesorio de agenda.
for engine in engines.values():
    with engine.begin() as db:
        db.execute(text("""DELETE FROM rol_funcion WHERE rol_id=2 AND funcion_id IN
            (SELECT id FROM funcion WHERE nombre='Consultar agenda y disponibilidad médica')"""))

@app.get("/__mediciones/integral")
def snapshot():
    with engines[1].connect() as db:
        result = {}
        for name in ("medicion_oftalmologica", "medicion_operacion", "medicion_operacion_registro", "bitacora"):
            result[name] = [dict(r) for r in db.execute(text(f"SELECT * FROM {name}")).mappings()]
        result["duplicados"] = db.scalar(text("""SELECT count(*) FROM (
            SELECT serie_version_id FROM medicion_oftalmologica WHERE estado='VIGENTE'
            GROUP BY serie_version_id HAVING count(*)>1) t"""))
    return json.loads(json.dumps(result, default=str))

if __name__ == "__main__":
    import uvicorn
    try:
        uvicorn.run(app, host="127.0.0.1", port=8000, log_level="warning")
    finally:
        fixture.close()
