"""Seguridad HTTP contra las bases sintéticas que prepara el adaptador integral."""
import json
from pathlib import Path
import runpy
import sys

API = Path(__file__).resolve().parents[3] / "clinica-oftalmologica-api"
sys.path.insert(0, str(API))
runpy.run_path(str(API / "scripts/run_backend_tests.py"), run_name="seguridad_local")
import httpx

BASE = "http://127.0.0.1:8000"
import psycopg
with httpx.Client(base_url=BASE, timeout=10) as client:
    def auth(user, rol, tenant=1):
        r = client.get("/__mediciones/session", params={"user":user,"rol":rol,"tenant":tenant})
        r.raise_for_status()
        return {"Authorization":"Bearer "+r.json()["token"]}
    report=[]
    def check(nombre, ruta, actor, esperado, method="GET", body=None):
        r=client.request(method, "/historial-clinico"+ruta, headers={**actor,"Idempotency-Key":"seguridad-"+nombre}, json=body)
        assert r.status_code==esperado,(nombre,r.status_code,r.text)
        report.append({"comprobacion":nombre,"http":r.status_code,"resultado":"aprobado"})
        return r.json()
    check("administrador", "/pacientes/101/mediciones",auth(1,1),403)
    check("recepcion", "/pacientes/101/mediciones",auth(50,4),403)
    check("medico_con_ambito", "/pacientes/101/mediciones",auth(40,2),200)
    check("medico_sin_ambito", "/pacientes/103/mediciones",auth(40,2),404)
    check("correccion_ajena", "/mediciones/1/correcciones",auth(40,2),404,"POST",
          {"revision_esperada":1,"motivo":"Prueba","nueva_medicion":{
          "tipo_medicion":"PRESION_INTRAOCULAR","ojo":"OD","unidad":"mmHg","metodo":"GOLDMANN",
          "condicion_medicion":"NO_APLICA","valor_numerico":"15","valor_original":{"valor":"15"}}})
    check("jwt_invalido","/mis-mediciones",{"Authorization":"Bearer invalid"},401)
    assert check("otro_paciente","/mis-mediciones",auth(20,3),200)["total"]==0
    assert check("otra_clinica","/mis-mediciones",auth(10,3,2),200)["total"]==0
    check("consulta_ajena_paciente","/mi-informacion/consultas/4/mediciones",auth(10,3),404)
    own=check("consulta_vigente_paciente","/mis-mediciones",auth(10,3),200)
    assert all("observaciones_profesionales" not in row for row in own["items"])
    # Se cambia solo el permiso de un rol sintético para probar LECTURA.
    with psycopg.connect(host="127.0.0.1",port=55439,user="sprint5_test",
                         dbname="si2_sprint5_mediciones_a_test") as db:
        row=db.execute("""SELECT rf.id,rf.accion_id FROM rol_funcion rf JOIN funcion f ON f.id=rf.funcion_id
           WHERE rf.rol_id=2 AND f.nombre='Gestionar mediciones oftalmológicas'""").fetchone()
        lectura=db.execute("SELECT id FROM accion WHERE nombre='LECTURA'").fetchone()[0]
        db.execute("UPDATE rol_funcion SET accion_id=%s WHERE id=%s",(lectura,row[0]));db.commit()
        try:
            check("lectura_sin_escritura","/pacientes/101/mediciones",auth(40,2),200)
            check("publicacion_denegada_lectura","/mediciones/2/visibilidad",auth(40,2),403,
                  "PATCH",{"revision_esperada":2,"visible_paciente":False,"motivo":"Prueba"})
        finally:
            db.execute("UPDATE rol_funcion SET accion_id=%s WHERE id=%s",(row[1],row[0]));db.commit()
    Path("docs/evidencias/mediciones-integral/seguridad.json").write_text(
        json.dumps(report,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print(json.dumps({"aprobadas":len(report),"fallidas":0}))
