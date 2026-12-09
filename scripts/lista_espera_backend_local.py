"""Solo pruebas: FastAPI real + PostgreSQL 55439/si2_sprint5_test desechable.

Recrea exclusivamente esa base de pruebas usando el fixture PostgreSQL existente.
Bloquea conexiones externas y .env; no sustituye endpoints funcionales.
La resolución de conexión SaaS se adapta a un esquema por tenant local.
"""
import os
import runpy
import sys
from datetime import time
from pathlib import Path
from types import SimpleNamespace

API = Path(__file__).resolve().parents[3] / 'clinica-oftalmologica-api'
sys.path.insert(0, str(API))
os.environ.update(LISTA_ESPERA_TEST_ALLOW='1',
    LISTA_ESPERA_TEST_DATABASE_URL='postgresql+psycopg://sprint5_test@127.0.0.1:55439/si2_sprint5_test')
runpy.run_path(str(API / 'scripts/run_backend_tests.py'), run_name='sprint5_mobile_safe')

from fastapi import HTTPException, Request
from sqlalchemy import text
from sqlalchemy.orm import Session
from app.main import app
from app.core.dependencies import get_db
from app.core.security import crear_tenant_access_token, decodificar_access_token
from app.modules.gestion_usuarios_seguridad.models.models import Usuario
from app.modules.gestion_agenda_citas.models.models import Cita
from app.modules.gestion_agenda_citas.models.lista_espera import OfertaCita
from app.modules.gestion_agenda_citas.services import lista_espera as s, citas
from tests.lista_espera_support import crear_esquema, sembrar, permisos, agendar
from tests.test_lista_espera_postgres import pg

fixture = pg.__wrapped__()
engine, dia = next(fixture)
with Session(engine) as db:
    for minuto in range(8 * 60, 13 * 60, 30):
        agendar(db, dia, inicio=time(minuto // 60, minuto % 60))
    cita_origen = db.query(Cita).filter_by(hora_inicio=time(9)).one().id

# Tenant B: otro esquema de LA MISMA base local desechable, sin datos de A.
with engine.begin() as connection:
    connection.execute(text('DROP SCHEMA IF EXISTS mobile_tenant_b CASCADE'))
    connection.execute(text('CREATE SCHEMA mobile_tenant_b'))
with engine.connect().execution_options(schema_translate_map={None: 'mobile_tenant_b'}) as connection:
    crear_esquema(connection)
    connection.commit()
    with Session(connection) as db:
        sembrar(db); permisos(db)

def local_db(request: Request):
    if request.client.host not in ('127.0.0.1', '::1'):
        raise HTTPException(403)
    try:
        claims = decodificar_access_token(request.headers.get('Authorization', '').removeprefix('Bearer '))
    except Exception:
        claims = {}
    tenant = claims.get('tenant_id', 1)
    with engine.connect().execution_options(schema_translate_map={None: 'mobile_tenant_b'} if tenant == 2 else {}) as connection:
        with Session(connection, autoflush=False) as db:
            db.info['tenant_context'] = SimpleNamespace(tenant_database_id=tenant)
            yield db

app.dependency_overrides[get_db] = local_db

@app.get('/__mobile/status')
def status():
    return {'entorno': 'sprint5-mobile-postgres-aislado', 'fecha': str(dia)}

@app.get('/__mobile/session/{usuario}')
def session(usuario: int, tenant: int = 1):
    roles = {1: 1, 10: 3, 20: 3}
    if usuario not in roles or tenant not in (1, 2):
        raise HTTPException(404)
    return {'token': crear_tenant_access_token(usuario, roles[usuario], tenant, tenant, f'SPRINT5-LOCAL-{tenant}')}

@app.post('/__mobile/liberar')
def liberar():
    with Session(engine) as db:
        citas.cancelar_cita(db, cita_origen, db.get(Usuario, 1))
    return {'ok': True}

@app.post('/__mobile/expirar')
def expirar():
    # Reloj de test en servidor; ejecuta el procesador real sin esperar 15 minutos.
    original = s.ahora
    try:
        with Session(engine) as db:
            row = db.query(OfertaCita).filter_by(estado='PENDIENTE').one()
            instante = row.fecha_expiracion
        s.ahora = lambda: instante
        with Session(engine) as db:
            return s.procesar_tenant(db)
    finally:
        s.ahora = original

if __name__ == '__main__':
    import uvicorn
    try:
        uvicorn.run(app, host='127.0.0.1', port=8000, log_level='warning')
    finally:
        fixture.close()
