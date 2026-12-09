"""Ejecuta el runner CLI real, adaptando SOLO la conexión SaaS a PostgreSQL local."""
import os
from pathlib import Path
import runpy
import sys
from types import SimpleNamespace

API = Path(__file__).resolve().parents[3] / 'clinica-oftalmologica-api'
sys.path.insert(0, str(API))
os.environ.update(LISTA_ESPERA_TEST_ALLOW='1', LISTA_ESPERA_OFERTA_MINUTOS='1',
    LISTA_ESPERA_TEST_DATABASE_URL='postgresql+psycopg://sprint5_test@127.0.0.1:55439/si2_sprint5_test',
    FCM_PROJECT_ID='', GOOGLE_APPLICATION_CREDENTIALS='')
runpy.run_path(str(API / 'scripts/run_backend_tests.py'), run_name='integral_runner_safe')

from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from app.modules.notificaciones_push import orquestador
from app.modules.gestion_agenda_citas.lista_espera_runner import main

engine = create_engine(os.environ['LISTA_ESPERA_TEST_DATABASE_URL'])

class FuenteLocal:
    def __init__(self, codigo):
        assert codigo == 'SPRINT5-LOCAL-1'

    def abrir(self):
        db = Session(engine, autoflush=False)
        db.info['tenant_context'] = SimpleNamespace(tenant_database_id=1)
        return SimpleNamespace(db=db, cerrar=db.close)

if __name__ == '__main__':
    orquestador.FuenteSesionesControlPlane = FuenteLocal
    try:
        raise SystemExit(main(['--empresa', 'SPRINT5-LOCAL-1', '--once']))
    finally:
        engine.dispose()
