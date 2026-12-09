"""Diez verificaciones HTTP reales; ejecutar tras D-admin en el entorno local aislado."""
import json
from pathlib import Path
import httpx

with httpx.Client(base_url='http://127.0.0.1:8000', timeout=10) as client:
    assert client.get('/__mobile/status').json()['entorno'] == 'sprint5-mobile-postgres-aislado'
    snapshot = client.get('/__integral/snapshot').json()
    assert snapshot['escenario'] == 'D-admin'
    def auth(user, tenant=1):
        token = client.get(f'/__integral/session/{user}', params={'tenant':tenant}).json()['token']
        return {'Authorization':'Bearer '+token}
    a,b,admin,read,tenant_b = auth(10),auth(20),auth(1),auth(60),auth(10,2)
    checks = [
        ('oferta_ajena', 'GET', '/agenda-citas/lista-espera/ofertas/2', a, 404),
        ('otra_oferta_ajena', 'GET', '/agenda-citas/lista-espera/ofertas/1', b, 404),
        ('cancelacion_ajena', 'PATCH', '/agenda-citas/lista-espera/solicitudes/2/cancelar', a, 404),
        ('lectura_sin_escritura', 'PATCH', '/agenda-citas/lista-espera/solicitudes/1/cancelar', read, 403),
        ('administrador_no_acepta', 'POST', '/agenda-citas/lista-espera/ofertas/2/aceptar', admin, 403),
        ('paciente_no_administra', 'GET', '/agenda-citas/lista-espera/solicitudes', a, 403),
        ('otra_clinica', 'GET', '/agenda-citas/lista-espera/ofertas/2', tenant_b, 404),
        ('jwt_invalido', 'GET', '/agenda-citas/lista-espera/mis-ofertas', {'Authorization':'Bearer invalid'}, 401),
    ]
    report=[]
    for label, method, path, headers, expected in checks:
        response=client.request(method,path,headers=headers)
        assert response.status_code==expected,(label,response.status_code)
        report.append({'comprobacion':label,'http':response.status_code,'resultado':'aprobado'})
    own=client.get('/agenda-citas/lista-espera/mis-ofertas',headers=tenant_b)
    assert own.status_code==200 and own.json()['total']==0
    repeated=client.post('/agenda-citas/lista-espera/ofertas/2/aceptar',headers=b)
    assert repeated.status_code==200 and repeated.json()['cita']['id']==2
    final=client.get('/__integral/snapshot').json()
    for table in ('citas','ofertas','notificaciones','eventos'):
        assert len(final[table])==len(snapshot[table]),table
    report.extend([{'comprobacion':'otra_clinica_vacia','http':200,'resultado':'aprobado'},
        {'comprobacion':'aceptacion_idempotente_sin_duplicados','http':200,'resultado':'aprobado'}])
    Path('docs/evidencias/integral/seguridad-http.json').write_text(json.dumps(report,indent=2),encoding='utf8')
    print(json.dumps({'comprobaciones_reales':len(report),'aprobadas':len(report),'fallidas':0}))
