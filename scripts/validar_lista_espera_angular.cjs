// Consume exclusivamente la API temporal y Angular local, sin modificar web.
const path = require('node:path');
const { chromium } = require(path.resolve(__dirname, '../../../clinica-oftalmologica-web/node_modules/@playwright/test'));
(async () => {
  const base = 'http://127.0.0.1:8000';
  const browser = await chromium.launch({channel: 'msedge'});
  try {
    const page = await browser.newPage({viewport: {width: 1440, height: 1000}});
    await page.route('**/*', r => [base, 'http://127.0.0.1:4200'].includes(new URL(r.request().url()).origin) ? r.continue() : r.abort());
    const status = await (await page.request.get(base + '/__mobile/status')).json();
    if (status.entorno !== 'sprint5-mobile-postgres-aislado') throw Error('Entorno no autorizado');
    const {token} = await (await page.request.get(base + '/__mobile/session/1')).json();
    await page.addInitScript(token => {
      localStorage.setItem('access_token', token);
      sessionStorage.setItem('sesion_empresa', JSON.stringify({codigo:'SPRINT5-LOCAL-1', nombre:'Clínica temporal Sprint 5', tenantId:1}));
    }, token);
    await page.goto('http://127.0.0.1:4200/lista-espera');
    const fase = process.argv[2];
    if (fase === 'reasignaciones') await page.getByRole('button', {name:'Reasignaciones',exact:true}).click();
    await page.locator('tbody tr').first().waitFor();
    const count = await page.locator('tbody tr').count();
    if (count !== 1) throw Error('Se esperaba un registro real, recibidos: ' + count);
    await page.screenshot({path: 'docs/evidencias/angular-' + fase + '.png', animations:'disabled'});
    process.stdout.write('Angular validó ' + fase + '\n');
  } finally { await browser.close(); }
})().catch(e => { process.stderr.write(e.message); process.exitCode = 1; });
