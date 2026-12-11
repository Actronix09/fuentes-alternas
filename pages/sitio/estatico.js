/* Capa que permite usar los tableros sin backend.
 *
 * Se carga primero en cada página. Reemplaza window.fetch para que las
 * consultas a /api/... se resuelvan con los JSON exportados (carpeta api/ de
 * cada sistema) y, cuando el filtro no se pudo exportar, lo aplica aquí.
 * Todo es relativo a la ubicación de este archivo, así que funciona igual en
 * https://usuario.github.io/repositorio/ que en una carpeta local.
 *
 * Atributos del <script>: data-sistema (agua | obras | sismos) y data-fecha.
 */
(function () {
  'use strict';
  const guion = document.currentScript;
  const RAIZ = new URL('./', guion.src).href;
  const SISTEMA = guion.dataset.sistema;
  const FECHA = guion.dataset.fecha || '';
  const DATOS = RAIZ + SISTEMA + '/';
  const fetchReal = window.fetch.bind(window);
  const MSG_BACKEND = 'Esta función necesita el backend; corre ./iniciar.sh';

  /* ---------- utilidades (mismo slug que pages/exportar.py) ---------- */
  function slug(s) {
    return String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
      .replace(/[^a-z0-9.]+/g, '-').replace(/^-+|-+$/g, '');
  }
  function respuesta(cuerpo, estado) {
    return new Response(JSON.stringify(cuerpo), {
      status: estado || 200, headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
  function error(estado, mensaje) { return respuesta({ error: mensaje, message: mensaje }, estado); }
  async function json(ruta) {
    const r = await fetchReal(DATOS + ruta);
    if (!r.ok) throw Object.assign(new Error('Sin exportar: ' + ruta), { estado: r.status });
    return r.json();
  }

  /* ---------- agua ---------- */
  const AGUA_FILTRADOS = ['resumen', 'curva_pr', 'clases', 'serie_mensual', 'alcaldias'];
  async function agua(punto, q) {
    const tipo = q.get('tipo') || 'Falta de agua';
    const desde = q.get('desde') || '2019-01-01';
    const hasta = q.get('hasta') || '2019-06-30';
    const alc = q.get('alcaldia') || '';
    const base = `${slug(tipo)}_${desde}_${hasta}`;
    if (AGUA_FILTRADOS.includes(punto)) {
      return json(`api/${punto}/${base}_${alc ? slug(alc) : 'todas'}.json`);
    }
    if (punto === 'colonias' || punto === 'puntos') {
      const filas = await json(`api/${punto}/${base}.json`);
      // Lo exportado es de toda la ciudad; con alcaldía se filtra aquí
      return alc ? filas.filter((f) => f.alcaldia === alc) : filas;
    }
    return json(`api/${punto}.json`);
  }

  /* ---------- obras ---------- */
  function patronIlike(q) {
    // Mismo criterio que ILIKE '%q%': % y _ son comodines, sin distinguir mayúsculas
    const re = q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/%/g, '.*').replace(/_/g, '.');
    return new RegExp(re, 'i');
  }
  function filtrarObras(obras, q) {
    const clase = q.get('clasificacion') || '';
    const texto = (q.get('q') || '').trim().slice(0, 200);
    const re = patronIlike(texto);
    return obras.filter((o) => (!clase || o.clasificacion === clase)
      && (!texto || re.test(o.nombre_obra || '') || re.test(o.folio || '')));
  }
  // La API devuelve los numeric de PostgreSQL como texto ("123.00"); se imita ese formato
  const dinero = (v) => (Math.round(v * 100) / 100).toFixed(2);
  function sumar(filas, campo) {
    const v = filas.map((f) => f[campo]).filter((x) => x !== null && x !== undefined);
    return v.length ? dinero(v.reduce((a, b) => a + Number(b), 0)) : null;
  }
  function resumenObras(base, obras) {
    const conAvance = obras.filter((o) => o.avance_fisico_pct !== null && o.avance_fisico_pct !== undefined);
    const grupos = new Map();
    for (const o of obras) {
      if (!grupos.has(o.clasificacion)) grupos.set(o.clasificacion, []);
      grupos.get(o.clasificacion).push(o);
    }
    const clasificaciones = [...grupos].map(([clasificacion, fs]) => ({
      clasificacion, obras: fs.length, aprobado: sumar(fs, 'aprobado'), pagado: sumar(fs, 'pagado'),
    })).sort((a, b) => Number(b.aprobado ?? -Infinity) - Number(a.aprobado ?? -Infinity));
    return Object.assign({}, base, {
      obras: obras.length,
      aprobado: sumar(obras, 'aprobado'),
      pagado: sumar(obras, 'pagado'),
      con_coordenadas: obras.filter((o) => o.latitud !== null && o.latitud !== undefined).length,
      avance_fisico_promedio: conAvance.length
        ? (conAvance.reduce((a, o) => a + Number(o.avance_fisico_pct), 0) / conAvance.length).toFixed(16) : null,
      obras_con_avance: conAvance.length,
      localidades: new Set(obras.map((o) => o.localidad).filter((x) => x !== null && x !== undefined)).size,
      clasificaciones,
    });
  }
  async function obras(punto, q) {
    if (punto === 'srft/obras') return filtrarObras(await json('api/srft/obras.json'), q);
    if (punto === 'srft/resumen') {
      const [base, todas] = await Promise.all([json('api/srft/resumen.json'), json('api/srft/obras.json')]);
      return resumenObras(base, filtrarObras(todas, q));
    }
    if (punto === 'srft/bitacora') return json('api/srft/bitacora.json');
    const m = punto.match(/^srft\/(proyecto|expediente)\/([^/]+)$/);
    if (m) return json(`api/srft/${m[1]}/${m[2]}.json`);
    throw Object.assign(new Error(MSG_BACKEND), { estado: 503 });
  }

  /* ---------- sismos ---------- */
  async function sismos(punto, q) {
    if (punto === 'bitacora' || punto === 'original' || punto === 'salud') return json(`api/${punto}.json`);
    // El rango de años es fijo (todo el catálogo); solo cambian estos tres filtros
    const mag = (parseFloat(q.get('mag_min') || '4.0')).toFixed(1);
    const clave = `${mag}_${q.get('variante') || 'corregida'}_${q.get('origen') || 'independientes'}`;
    const datos = await json(`api/${punto}/${clave}.json`);
    if (punto === 'eventos') {
      const { cols, filas, ...resto } = datos;
      resto.eventos = filas.map((f) => Object.fromEntries(cols.map((c, i) => [c, f[i]])));
      return resto;
    }
    return datos;
  }

  const MANEJADORES = { agua, obras, sismos };

  /* ---------- fetch ---------- */
  window.fetch = async function (entrada, opciones) {
    let url;
    try {
      const crudo = entrada instanceof Request ? entrada.url : String(entrada);
      url = new URL(crudo, location.href);
    } catch (e) { return fetchReal(entrada, opciones); }
    if (url.origin !== location.origin || !url.pathname.startsWith('/api/')) {
      return fetchReal(entrada, opciones);
    }
    const metodo = ((opciones && opciones.method) || (entrada instanceof Request && entrada.method) || 'GET').toUpperCase();
    const punto = url.pathname.slice('/api/'.length).replace(/\/$/, '');
    if (metodo !== 'GET') return error(501, punto === 'grafo/sparql'
      ? 'La consulta SPARQL necesita el backend; corre ./iniciar.sh' : MSG_BACKEND);
    try {
      return respuesta(await MANEJADORES[SISTEMA](punto, url.searchParams));
    } catch (e) {
      return error(e.estado || 404, e.estado === 503 ? e.message : 'Este dato no se exportó a la versión estática (' + punto + ')');
    }
  };

  /* ---------- enlaces a /api/... (abren el JSON exportado) ---------- */
  function archivoJson(ruta) {
    const p = ruta.slice('/api/'.length).replace(/\/$/, '').split('?')[0];
    if (SISTEMA === 'obras' || SISTEMA === 'sismos' || SISTEMA === 'agua') return DATOS + 'api/' + p + '.json';
    return null;
  }
  function reescribirEnlaces(raiz) {
    for (const a of raiz.querySelectorAll('a[href^="/api/"]')) {
      const destino = archivoJson(a.getAttribute('href'));
      if (destino) a.setAttribute('href', destino);
    }
  }
  function observarEnlaces() {
    reescribirEnlaces(document);
    new MutationObserver((cambios) => {
      for (const c of cambios) for (const n of c.addedNodes) {
        if (n.nodeType === 1) { if (n.matches && n.matches('a[href^="/api/"]')) reescribirEnlaces(n.parentNode); else reescribirEnlaces(n); }
      }
    }).observe(document.documentElement, { childList: true, subtree: true });
  }

  /* ---------- aviso visible ---------- */
  function aviso() {
    if (window.top !== window.self) return;     // dentro de un iframe no se repite
    const barra = document.createElement('div');
    barra.setAttribute('role', 'note');
    barra.style.cssText = 'background:#fff4d6;color:#4a3b00;border-bottom:1px solid #e0c46b;padding:.4rem .8rem;' +
      'font:14px/1.4 system-ui,sans-serif;text-align:center;position:relative;z-index:10000';
    const inicio = document.createElement('a');
    inicio.href = RAIZ;
    inicio.textContent = 'Inicio';
    inicio.style.cssText = 'color:inherit;font-weight:600';
    barra.append('Versión estática' + (FECHA ? ': datos exportados el ' + FECHA : '') +
      '. Para la versión con backend, ./iniciar.sh · ', inicio);
    document.body.prepend(barra);
  }

  document.addEventListener('DOMContentLoaded', () => { observarEnlaces(); aviso(); });
})();
