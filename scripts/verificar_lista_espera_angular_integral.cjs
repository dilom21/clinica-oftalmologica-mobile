const path = require('node:path');
const assert = require('node:assert/strict');
const {chromium, expect} = require(path.resolve(__dirname, '../../../clinica-oftalmologica-web/node_modules/@playwright/test'));
const base = 'http://127.0.0.1:8000';
(async () => {
  const mode = process.argv[2];
  const browser = await chromium.launch({channel: 'msedge'});
  try {
    const page = await browser.newPage({viewport:{width:1440,height:1000}});
    await page.route('**/*', r => [base,'http://127.0.0.1:4200'].includes(new URL(r.request().url()).origin) ? r.continue() : r.abort());
    const data = await (await page.request.get(base + '/__integral/snapshot')).json();
    assert.ok(['A','B','C','D-paciente','D-admin'].includes(data.escenario));
    const user = mode === 'lectura' ? 60 : 1;
    const {token} = await (await page.request.get(base + '/__integral/session/' + user)).json();
    await page.addInitScript(token => {
      localStorage.setItem('access_token',token);
      sessionStorage.setItem('sesion_empresa',JSON.stringify({codigo:'SPRINT5-LOCAL-1',nombre:'Clínica temporal de validación',tenantId:1}));
    },token);
    await page.goto('http://127.0.0.1:4200/lista-espera');
    await expect(page.locator('tbody tr')).toHaveCount(data.solicitudes.length);
    await expect(page.locator('.indicador strong')).toHaveCount(6);
    const count = (rows,state) => rows.filter(r=>r.estado===state).length;
    await expect(page.locator('.indicador strong')).toHaveText([
      count(data.solicitudes,'ACTIVA'),count(data.ofertas,'PENDIENTE'),count(data.ofertas,'ACEPTADA'),
      count(data.ofertas,'RECHAZADA'),count(data.ofertas,'EXPIRADA'),count(data.vacantes,'LIBERADA')
    ].map(String));
    if (mode === 'solicitudes') {
      await page.getByLabel('Fecha preferida',{exact:true}).fill(data.citas[0].fecha);
      await page.getByRole('button',{name:'Aplicar filtros'}).click();
      await expect(page.locator('tbody tr')).toHaveCount(data.solicitudes.length);
      const response = page.waitForResponse(r=>r.url().includes('/lista-espera/solicitudes?')&&r.url().includes('page_size=10'));
      await page.getByLabel('Registros por página').selectOption('10');
      assert.equal((await response).status(),200);
    }
    if (mode === 'lectura') {
      await expect(page.locator('button[aria-label^="Cancelar solicitud"]')).toHaveCount(0);
      const response = await page.request.patch(base + '/agenda-citas/lista-espera/solicitudes/1/cancelar',{headers:{Authorization:'Bearer '+token}});
      assert.equal(response.status(),403);
    } else if (mode === 'cancelar') {
      await page.getByRole('button',{name:'Cancelar solicitud 1',exact:true}).click();
      await expect(page.locator('dialog')).toBeVisible();
      const patch = page.waitForResponse(r=>r.request().method()==='PATCH');
      await page.locator('dialog').getByRole('button',{name:'Confirmar cancelación'}).click();
      assert.equal((await patch).status(),200);
      await expect(page.locator('dialog')).toHaveCount(0);
      await expect(page.locator('tbody tr').first()).toContainText('Cancelada');
    } else if (mode === 'final') {
      await page.getByRole('button',{name:'Ofertas',exact:true}).click();
      await expect(page.locator('tbody tr')).toHaveCount(data.ofertas.length);
      const labels = {ACEPTADA:'Aceptada',RECHAZADA:'Rechazada',EXPIRADA:'Expirada',CANCELADA:'Cancelada',PENDIENTE:'Pendiente'};
      for (const row of data.ofertas) await expect(page.locator('tbody tr').filter({has:page.locator('td.identificador').filter({hasText:new RegExp('^#'+row.id+'$')})})).toContainText(labels[row.estado]);
      await page.screenshot({path:`docs/evidencias/integral/${data.escenario}-angular-ofertas.png`,animations:'disabled'});
      await page.getByRole('button',{name:'Reasignaciones',exact:true}).click();
      await expect(page.locator('tbody tr')).toHaveCount(data.ofertas.filter(o=>o.estado==='ACEPTADA').length);
      // Mismo filtro/rango y tamaño del servidor; la ausencia de estado no altera métricas.
      await page.screenshot({path:`docs/evidencias/integral/${data.escenario}-angular-reasignaciones.png`,animations:'disabled'});
      await page.setViewportSize({width:390,height:844});
      await expect.poll(()=>page.locator('app-sidebar aside').evaluate(e=>e.getBoundingClientRect().right)).toBeLessThanOrEqual(0);
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    }
    await page.screenshot({path:`docs/evidencias/integral/${data.escenario}-angular-${mode}.png`,animations:'disabled'});
    process.stdout.write(JSON.stringify({escenario:data.escenario,modo:mode,resultado:'aprobado'})+'\n');
  } finally {await browser.close();}
})().catch(e=>{process.stderr.write(e.message);process.exitCode=1;});
