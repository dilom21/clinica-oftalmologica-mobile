"""Fase 5. Adaptador desechable: reutiliza el entorno de la fase 4.

TRUNCATE se limita a public en 127.0.0.1:55439/si2_sprint5_test.
Los endpoints funcionales, JWT, RBAC, transacciones y runner son los reales.
No ejecutar simultáneamente con otras pruebas que usen esa base temporal.
"""
import json
import os
from pathlib import Path
import subprocess
import sys

os.environ.update(LISTA_ESPERA_OFERTA_MINUTOS='1', FCM_PROJECT_ID='', GOOGLE_APPLICATION_CREDENTIALS='')
import lista_espera_backend_local as entorno
from fastapi import HTTPException
from sqlalchemy import text
from sqlalchemy.orm import Session
from app.core import config
from app.modules.notificaciones_push.models.models import DispositivoPush
from tests.lista_espera_support import TABLES, sembrar, permisos, agendar

app = entorno.app
ESCENARIO = None
EVIDENCIAS = Path(__file__).resolve().parents[1] / 'docs/evidencias/integral'

@app.post('/__integral/preparar/{nombre}')
def preparar(nombre: str):
    global ESCENARIO
    if nombre not in ('A', 'B', 'C', 'D-paciente', 'D-admin'):
        raise HTTPException(400)
    with Session(entorno.engine) as db:
        assert db.scalar(text('SELECT current_database()')) == 'si2_sprint5_test'
        db.execute(text('TRUNCATE TABLE ' + ','.join('public.' + name for name in TABLES) + ' RESTART IDENTITY CASCADE'))
        db.commit()
        dia = sembrar(db)
        permisos(db)
        for user in (10, 20):
            db.add(DispositivoPush(usuario_id=user, token_fcm=f'synthetic-offline-device-{user}-not-a-real-token', plataforma='ANDROID', activo=True))
        db.commit()
        origen = agendar(db, dia)
        origen_id = origen.id
    ESCENARIO = nombre
    return {'escenario': nombre, 'fecha': str(dia), 'cita_origen': origen_id, 'oferta_minutos': config.LISTA_ESPERA_OFERTA_MINUTOS}

@app.get('/__integral/session/{usuario}')
def session(usuario: int, tenant: int = 1):
    roles = {1: 1, 10: 3, 20: 3, 30: 3, 60: 5}
    if usuario not in roles or tenant not in (1, 2):
        raise HTTPException(404)
    return {'token': entorno.crear_tenant_access_token(usuario, roles[usuario], tenant, tenant, f'SPRINT5-LOCAL-{tenant}')}

def filas(db, sql):
    return [dict(row) for row in db.execute(text(sql)).mappings()]

@app.get('/__integral/snapshot')
def snapshot():
    with Session(entorno.engine) as db:
        result = {
            'escenario': ESCENARIO,
            'solicitudes': filas(db, 'SELECT id,paciente_id,estado,fecha_solicitud FROM lista_espera ORDER BY id'),
            'ofertas': filas(db, 'SELECT id,lista_espera_id,vacante_cita_id,estado,cita_generada_id,fecha_generacion,fecha_expiracion FROM oferta_cita ORDER BY id'),
            'vacantes': filas(db, 'SELECT id,cita_evento_id,estado FROM vacante_cita ORDER BY id'),
            'citas': filas(db, 'SELECT id,paciente_id,estado,fecha,hora_inicio,hora_fin FROM cita ORDER BY id'),
            'eventos': filas(db, 'SELECT id,cita_id,tipo,estado_anterior,estado_nuevo,clave_idempotencia FROM cita_evento ORDER BY id'),
            'notificaciones': filas(db, "SELECT id,usuario_id,tipo,evento_clave,datos,cancelada_en FROM notificacion WHERE evento_clave LIKE 'oferta:%' ORDER BY id"),
            'entregas': filas(db, "SELECT e.notificacion_id,e.estado,e.codigo_ultimo_error FROM notificacion_entrega e JOIN notificacion n ON n.id=e.notificacion_id WHERE n.evento_clave LIKE 'oferta:%' ORDER BY e.id"),
            'bitacora': filas(db, 'SELECT accion,entidad_afectada,id_registro_afectado,usuario_id FROM bitacora ORDER BY id'),
            'duplicados_intentos': db.scalar(text('SELECT count(*) FROM (SELECT vacante_cita_id,lista_espera_id FROM oferta_cita GROUP BY 1,2 HAVING count(*)>1) t')),
            'duplicados_reservas': db.scalar(text("SELECT count(*) FROM (SELECT oftalmologo_id,fecha,hora_inicio FROM cita WHERE estado<>'CANCELADA' GROUP BY 1,2,3 HAVING count(*)>1) t")),
            'duplicados_eventos': db.scalar(text('SELECT count(*) FROM (SELECT clave_idempotencia FROM cita_evento GROUP BY 1 HAVING count(*)>1) t')),
            'duplicados_notificaciones': db.scalar(text('SELECT count(*) FROM (SELECT evento_clave FROM notificacion GROUP BY 1 HAVING count(*)>1) t')),
        }
    return json.loads(json.dumps(result, default=str))

@app.post('/__integral/runner')
def runner():
    result = subprocess.run([sys.executable, '-B', str(Path(__file__).with_name('lista_espera_runner_local.py'))],
        capture_output=True, text=True, timeout=30)
    report = {'exit_code': result.returncode, 'stdout': result.stdout, 'stderr': result.stderr,
        'firebase_configurado': bool(config.FCM_PROJECT_ID), 'oferta_minutos': config.LISTA_ESPERA_OFERTA_MINUTOS}
    EVIDENCIAS.mkdir(parents=True, exist_ok=True)
    path = EVIDENCIAS / f'{ESCENARIO}-runner.json'
    anteriores = json.loads(path.read_text(encoding='utf8')) if path.exists() else []
    if not isinstance(anteriores, list):
        anteriores = [anteriores]
    anteriores.append(report)
    path.write_text(json.dumps(anteriores, indent=2), encoding='utf8')
    return report

@app.post('/__integral/evidencia')
def evidencia():
    result = snapshot()
    EVIDENCIAS.mkdir(parents=True, exist_ok=True)
    (EVIDENCIAS / f'{ESCENARIO}-postgresql.json').write_text(json.dumps(result, indent=2), encoding='utf8')
    return result

if __name__ == '__main__':
    import uvicorn
    try:
        uvicorn.run(app, host='127.0.0.1', port=8000, log_level='warning')
    finally:
        entorno.fixture.close()
