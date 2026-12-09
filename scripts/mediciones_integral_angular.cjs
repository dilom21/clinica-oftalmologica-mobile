const path=require('node:path'), fs=require('node:fs');
const {chromium,expect}=require(path.resolve(__dirname,'../../../clinica-oftalmologica-web/node_modules/@playwright/test'));
(async()=>{
 const mode=process.argv[2],base='http://127.0.0.1:8000';
 const browser=await chromium.launch({channel:'msedge'});
 try{
 const page=await browser.newPage({viewport:{width:1440,height:1050}});
 const token=(await(await page.request.get(base+'/__mediciones/session')).json()).token;
 await page.addInitScript(token=>{localStorage.setItem('access_token',token);sessionStorage.setItem('sesion_empresa',JSON.stringify({codigo:'TEST-1',nombre:'Clínica sintética',tenantId:1}));},token);
 await page.route('**/seguridad/tenant/empresas',r=>r.fulfill({json:[{codigo:'TEST-1',nombre:'Clínica sintética'}]}));
 const dir='docs/evidencias/mediciones-integral';fs.mkdirSync(dir,{recursive:true});
 async function consulta(id){await page.goto('http://127.0.0.1:4200/mediciones/101/consultas/'+id);await expect(page.getByRole('heading',{name:'Registrar mediciones',exact:true})).toBeVisible({timeout:20000});}
 async function publicarTodas(){for(let i=0;i<15;i++){const botones=page.getByRole('button',{name:'Autorizar',exact:true});const antes=await botones.count();if(!antes)break;await botones.first().click();await page.getByLabel('Motivo',{exact:true}).fill('Publicación integral');await page.getByRole('button',{name:'Confirmar autorización'}).click();await expect(page.getByRole('dialog')).toHaveCount(0);await expect(botones).toHaveCount(antes-1);}}
 async function agregar(tipo,ojo,datos){
 const f=page.locator('app-formulario-mediciones');await f.locator('select[name=tipo]').selectOption(tipo);await f.locator('select[name=ojo]').selectOption(ojo);
 for(const [nombre,valor] of Object.entries(datos)){const input=f.locator('[name="'+nombre+'"]');if((await input.evaluate(e=>e.tagName))==='SELECT')await input.selectOption(valor==='true'?{label:'Cualitativo'}:valor);else await input.fill(valor);}
 await f.getByRole('button',{name:'Añadir al lote'}).click();
 }
 async function guardar(){await page.getByRole('button',{name:'Revisar y guardar lote'}).click();await page.getByRole('button',{name:'Confirmar registro',exact:true}).click();await expect(page.getByRole('dialog')).toHaveCount(0);}
 if(mode==='registro'){
 await page.goto('http://127.0.0.1:4200/historial-clinico');
 await page.getByText('Prueba 101',{exact:false}).first().click();
 await page.getByRole('tab',{name:/Consultas/}).click();
 await page.locator('app-consulta-clinica-card').first().getByRole('link',{name:'Mediciones oftalmológicas',exact:true}).click();
 await page.screenshot({path:dir+'/angular-acceso.png',fullPage:true});
 await expect(page.getByRole('heading',{name:'Registrar mediciones',exact:true})).toBeVisible({timeout:20000});
 // La consulta seleccionada por CU13 puede variar por fecha/id.
 await consulta(1);
 await agregar('PRESION_INTRAOCULAR','OD',{presion:'15.50'});
 await agregar('PRESION_INTRAOCULAR','OI',{presion:'16.25'});
 await agregar('AGUDEZA_VISUAL','OD',{snellen:'20/40',distancia:'600',privadas:'Nota profesional sintética privada',publicables:'Observación autorizable'});
 await agregar('AGUDEZA_VISUAL','OI',{cualitativo:'true',resultado:'CONTAR_DEDOS',distancia:'100'});
 await agregar('REFRACCION','OD',{esfera:'-1.250',cilindro:'-0.500',eje:'90'});
 await agregar('REFRACCION','OI',{esfera:'0',cilindro:''});
 await guardar();await expect(page.locator('tbody tr')).toHaveCount(6);
 }else if(mode==='publicar'){
 await consulta(1);await publicarTodas();
 }else if(mode==='segunda'){
 await consulta(2);await page.getByLabel('Fecha de medición').fill('2026-12-10T10:00');
 await agregar('PRESION_INTRAOCULAR','OD',{presion:'14.75'});
 await agregar('PRESION_INTRAOCULAR','OI',{presion:'16.00'});
 await agregar('AGUDEZA_VISUAL','OD',{snellen:'20/20',distancia:'600'});
 await agregar('REFRACCION','OD',{esfera:'-1.000',cilindro:'-0.500',eje:'100'});
 await guardar();await publicarTodas();
 await page.getByRole('link',{name:'Evolución oftalmológica',exact:true}).click();
 await expect(page.getByRole('heading',{name:'Evolución oftalmológica',exact:true})).toBeVisible();
 await page.locator('select[name=tipo]').selectOption('PRESION_INTRAOCULAR');await page.getByRole('button',{name:'Aplicar filtros'}).click();await expect(page.locator('app-grafico-evolucion circle')).toHaveCount(4);
 }else if(mode==='corregir'){
 await consulta(1);const row=page.locator('tbody tr').filter({hasText:'PRESION_INTRAOCULAR · OD'});await row.getByRole('button',{name:'Corregir',exact:true}).click();
 const d=page.getByRole('dialog');await d.getByLabel('Presión (mmHg)').fill('17.125');await d.getByRole('button',{name:'Revisar corrección'}).click();await d.getByLabel('Motivo de corrección').fill('Corrección integral de transcripción');await d.getByRole('button',{name:'Confirmar corrección'}).click();await expect(page.getByRole('dialog')).toHaveCount(0);
 await page.locator('tbody tr').filter({hasText:'17.125'}).getByRole('button',{name:'Detalle y versiones'}).click();await expect(page.getByRole('dialog')).toContainText('REEMPLAZADA');
 }else if(mode==='nueva-publicada'){
 await consulta(1);await page.locator('tbody tr').filter({hasText:'17.125'}).getByRole('button',{name:'Autorizar',exact:true}).click();await page.getByLabel('Motivo',{exact:true}).fill('Revisión de corrección');await page.getByRole('button',{name:'Confirmar autorización'}).click();await expect(page.getByRole('dialog')).toHaveCount(0);
 }else if(mode==='revocar'){
 await consulta(1);await page.locator('tbody tr').filter({hasText:'17.125'}).getByRole('button',{name:'Revocar',exact:true}).click();await page.getByLabel('Motivo',{exact:true}).fill('Revocación integral');await page.getByRole('button',{name:'Confirmar revocación'}).click();await expect(page.getByRole('dialog')).toHaveCount(0);
 }else throw Error('Modo desconocido');
 await page.screenshot({path:dir+'/angular-'+mode+'.png',fullPage:true});
 const sql=await(await page.request.get(base+'/__mediciones/integral')).json();fs.writeFileSync(dir+'/'+mode+'-postgresql.json',JSON.stringify(sql,null,2));
 console.log(JSON.stringify({mode,resultado:'aprobado'}));
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
