#!/usr/bin/env python3
"""Exporta los tres tableros a una versión estática (pages/sitio/).

Requisitos: los tres sistemas corriendo (./iniciar.sh). Solo hace peticiones
GET a las APIs y a las páginas; no escribe en ninguna base de datos. Usa solo
la biblioteca estándar y reconstruye pages/sitio/ desde cero en cada corrida.

    python3 pages/exportar.py

Las direcciones se pueden cambiar con las variables FA_SISMOS, FA_AGUA,
FA_OBRAS y FA_SISMOS_ORIGINAL.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import re
import shutil
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SITIO = REPO / "pages" / "sitio"
PLANTILLAS = REPO / "pages" / "plantillas"

SISMOS = os.environ.get("FA_SISMOS", "http://127.0.0.1:8091")
AGUA = os.environ.get("FA_AGUA", "http://127.0.0.1:8092")
OBRAS = os.environ.get("FA_OBRAS", "http://127.0.0.1:8093")
SISMOS_ORIGINAL = os.environ.get("FA_SISMOS_ORIGINAL", "http://127.0.0.1:8094")

FECHA = dt.date.today().isoformat()
HILOS = 4                      # pocas consultas a la vez: son los contenedores del usuario
CONTEOS: dict[str, dict[str, int]] = {}   # sistema -> endpoint -> archivos escritos


# ---------------------------------------------------------------- utilidades
def fallar(mensaje: str) -> None:
    sys.exit(f"ERROR: {mensaje}")


def slug(texto: str) -> str:
    """Mismo algoritmo que slug() de pages/plantillas/estatico.js."""
    s = unicodedata.normalize("NFD", str(texto))
    s = "".join(c for c in s if unicodedata.category(c) != "Mn").lower()
    return re.sub(r"[^a-z0-9.]+", "-", s).strip("-")


def get(url: str) -> bytes:
    ultimo = None
    for intento in range(3):
        try:
            req = urllib.request.Request(url, method="GET", headers={"Accept-Encoding": "identity"})
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            raise RuntimeError(f"GET {url} respondió {e.code}") from e
        except Exception as e:  # red: se reintenta
            ultimo = e
    raise RuntimeError(f"GET {url} falló: {ultimo}")


def get_texto(url: str) -> str:
    return get(url).decode("utf-8")


def get_json(url: str):
    return json.loads(get(url))


def escribir(ruta: Path, contenido: bytes | str) -> None:
    ruta.parent.mkdir(parents=True, exist_ok=True)
    ruta.write_bytes(contenido if isinstance(contenido, bytes) else contenido.encode("utf-8"))


def escribir_json(ruta: Path, objeto, sistema: str | None = None, endpoint: str | None = None) -> None:
    escribir(ruta, json.dumps(objeto, ensure_ascii=False, separators=(",", ":")))
    if sistema:
        CONTEOS.setdefault(sistema, {})
        CONTEOS[sistema][endpoint] = CONTEOS[sistema].get(endpoint, 0) + 1


def reemplazar(texto: str, viejo: str, nuevo: str, donde: str, veces: int | None = None) -> str:
    """Reemplazo explícito que falla si el patrón no está (o no aparece `veces` veces)."""
    n = texto.count(viejo)
    if n == 0 or (veces is not None and n != veces):
        fallar(f"en {donde} se esperaba {veces or 'al menos 1'} aparición de {viejo!r} y hay {n}")
    return texto.replace(viejo, nuevo)


def reemplazar_re(texto: str, patron: str, nuevo: str, donde: str) -> str:
    resultado, n = re.subn(patron, nuevo, texto)
    if n == 0:
        fallar(f"en {donde} no se encontró el patrón {patron!r}")
    return resultado


def inyectar_shim(html: str, relativo: str, sistema: str, donde: str) -> str:
    """Pone estatico.js como primer script de la página."""
    etiqueta = f'<script src="{relativo}estatico.js" data-sistema="{sistema}" data-fecha="{FECHA}"></script>'
    nuevo, n = re.subn(r"(<head[^>]*>)", lambda m: m.group(1) + etiqueta, html, count=1, flags=re.I)
    if n != 1:
        fallar(f"{donde}: no tiene <head> donde insertar estatico.js")
    return nuevo


def sin_rutas_absolutas(html: str, donde: str) -> None:
    """Después de reescribir, no debe quedar ningún href/src absoluto a la raíz del servidor."""
    restos = re.findall(r"""(?:href|src|action)=["']/(?!/)[^"']*""", html)
    if restos:
        fallar(f"{donde} conserva rutas absolutas: {restos[:5]}")
    if re.search(r"127\.0\.0\.1|localhost", html):
        fallar(f"{donde} conserva una dirección local")


def en_paralelo(tareas, funcion):
    with ThreadPoolExecutor(max_workers=HILOS) as pool:
        return list(pool.map(funcion, tareas))


def tamano(ruta: Path) -> int:
    return sum(f.stat().st_size for f in ruta.rglob("*") if f.is_file())


def mb(n: int) -> str:
    return f"{n / 1e6:.1f} MB"


def copiar_estaticos(base: str, nombres: list[str], destino: Path) -> None:
    for nombre in nombres:
        escribir(destino / nombre, get(f"{base}/static/{nombre}"))


# ---------------------------------------------------------------------- agua
def exportar_agua() -> None:
    print("== Agua")
    destino = SITIO / "agua"
    api = destino / "api"
    html = get_texto(f"{AGUA}/")

    opciones = get_json(f"{AGUA}/api/opciones")
    tipos, alcaldias = opciones["tipos"], opciones["alcaldias"]
    periodos = re.findall(r'<option value="(\d{4}-\d\d-\d\d),(\d{4}-\d\d-\d\d)"', html)
    if len(periodos) != 9 or len(tipos) != 3 or len(alcaldias) != 16:
        fallar(f"agua: se esperaban 9 periodos, 3 tipos y 16 alcaldías y hay {len(periodos)}, {len(tipos)}, {len(alcaldias)}")
    if len({slug(a) for a in alcaldias}) != 16 or len({slug(t) for t in tipos}) != 3:
        fallar("agua: dos nombres distintos producen el mismo slug")

    # Sin filtro de alcaldía no se puede reconstruir en el navegador: resumen, curva_pr, clases,
    # serie_mensual y alcaldias se exportan por tipo × periodo × alcaldía (y "toda la ciudad").
    def un_filtrado(t):
        endpoint, tipo, (desde, hasta), alc = t
        q = {"tipo": tipo, "desde": desde, "hasta": hasta}
        if alc:
            q["alcaldia"] = alc
        datos = get_json(f"{AGUA}/api/{endpoint}?{urllib.parse.urlencode(q)}")
        nombre = f"{slug(tipo)}_{desde}_{hasta}_{slug(alc) if alc else 'todas'}.json"
        escribir_json(api / endpoint / nombre, datos, "agua", endpoint)

    tareas = [(e, t, p, a) for e in ("resumen", "curva_pr", "clases", "serie_mensual", "alcaldias")
              for t in tipos for p in periodos for a in [None, *alcaldias]]
    en_paralelo(tareas, un_filtrado)
    print(f"   filtrados: {len(tareas)} archivos")

    # colonias y puntos: solo "toda la ciudad"; con alcaldía se filtran en estatico.js
    def un_ciudad(t):
        tipo, (desde, hasta) = t
        q = urllib.parse.urlencode({"tipo": tipo, "desde": desde, "hasta": hasta})
        base = f"{slug(tipo)}_{desde}_{hasta}.json"
        colonias = get_json(f"{AGUA}/api/colonias?{q}")
        for fila in colonias:
            if fila["alcaldia"] not in alcaldias:
                fallar(f"agua: colonia con alcaldía inesperada {fila['alcaldia']!r}")
        escribir_json(api / "colonias" / base, colonias, "agua", "colonias")

        # /api/puntos no trae alcaldía, y hay nombres de colonia repetidos entre alcaldías.
        # Se etiqueta cada punto con la alcaldía pidiendo la misma muestra por alcaldía:
        # el orden es md5(folio), así que un punto de la muestra de la ciudad está también
        # en la de su alcaldía.
        ciudad = get_json(f"{AGUA}/api/puntos?{q}")
        donde: dict[tuple, set] = {}
        for alc in alcaldias:
            for p in get_json(f"{AGUA}/api/puntos?{q}&{urllib.parse.urlencode({'alcaldia': alc})}"):
                donde.setdefault(llave_punto(p), set()).add(alc)
        for p in ciudad:
            if p.get("colonia") is None:
                p["alcaldia"] = None
                continue
            alcs = donde.get(llave_punto(p), set())
            if len(alcs) != 1:
                fallar(f"agua: no se pudo asignar alcaldía a un punto ({tipo}, {desde}, {hasta}): {p} -> {alcs}")
            p["alcaldia"] = next(iter(alcs))
        escribir_json(api / "puntos" / base, ciudad, "agua", "puntos")

    en_paralelo([(t, p) for t in tipos for p in periodos], un_ciudad)
    print(f"   colonias y puntos: {len(tipos) * len(periodos)} archivos de cada uno")

    for nombre in ("opciones", "original", "ubicacion", "bitacora", "salud", "grafo"):
        escribir_json(api / f"{nombre}.json", get_json(f"{AGUA}/api/{nombre}"), "agua", nombre)

    # Página del tablero
    html = reemplazar(html, '"/static/', '"static/', "agua/index.html")
    html = reemplazar(html, 'href="/api/original"', 'href="api/original.json"', "agua/index.html", 1)
    html = reemplazar(html, 'href="/sistema/grafo.html"', 'href="sistema/grafo.html"', "agua/index.html", 1)
    html = reemplazar(html, 'href="/sistema/"', 'href="sistema/"', "agua/index.html", 1)
    html = inyectar_shim(html, "../", "agua", "agua/index.html")
    sin_rutas_absolutas(html, "agua/index.html")
    escribir(destino / "index.html", html)
    copiar_estaticos(AGUA, ["estilos.css", "comun.js", "app.js"], destino / "static")

    # Interfaz original del artículo (agua/sistema/): se copia del repositorio y se completan
    # los dos archivos que genera el servidor.
    origen = REPO / "agua-reportes-sacmex" / "original" / "frontend"
    sistema = destino / "sistema"
    shutil.copytree(origen, sistema, ignore=shutil.ignore_patterns("kg_demo.ttl", "consumo.json"))
    escribir(sistema / "consumo.json", get(f"{AGUA}/sistema/consumo.json"))
    escribir(sistema / "kg_demo.ttl", get(f"{AGUA}/sistema/kg_demo.ttl"))
    for nombre in ("index.html", "mapa.html", "vecindad.html", "grafo.html"):
        ruta = sistema / nombre
        texto = ruta.read_text(encoding="utf-8")
        if nombre == "index.html":
            texto = reemplazar(texto, '<a href="/">Reportes ciudadanos', '<a href="../index.html">Reportes ciudadanos',
                               "agua/sistema/index.html", 1)
        texto = inyectar_shim(texto, "../../", "agua", f"agua/sistema/{nombre}")
        ruta.write_text(texto, encoding="utf-8")
    # Texto de ayuda de i18n.js con una dirección local de ejemplo (aparece en español y en inglés)
    i18n = sistema / "assets" / "i18n.js"
    i18n.write_text(reemplazar(i18n.read_text(encoding="utf-8"), "http://localhost:8000/", "http://tu-equipo:8000/",
                               "agua/sistema/assets/i18n.js", 2), encoding="utf-8")
    nav = sistema / "assets" / "nav.js"
    nav.write_text(reemplazar(nav.read_text(encoding="utf-8"), '<a href="/">Reportes ciudadanos</a>',
                              '<a href="../index.html">Reportes ciudadanos</a>', "agua/sistema/assets/nav.js", 1),
                   encoding="utf-8")
    CONTEOS["agua"]["sistema (archivos copiados)"] = sum(1 for f in sistema.rglob("*") if f.is_file())


def llave_punto(p: dict) -> tuple:
    return (p["latitud"], p["longitud"], p["fecha"], p["colonia"], p["metodo_ubicacion"])


# --------------------------------------------------------------------- obras
def exportar_obras() -> None:
    print("== Obras")
    destino = SITIO / "obras"
    api = destino / "api" / "srft"

    resumen = get_json(f"{OBRAS}/api/srft/resumen")
    obras = get_json(f"{OBRAS}/api/srft/obras")
    escribir_json(api / "resumen.json", resumen, "obras", "resumen")
    escribir_json(api / "obras.json", obras, "obras", "obras")
    escribir_json(api / "bitacora.json", get_json(f"{OBRAS}/api/srft/bitacora"), "obras", "bitacora")

    lista = get_texto(f"{OBRAS}/expedientes/")
    folios_exp = sorted(set(re.findall(r'href="/expedientes/([A-Za-z0-9]+)"', lista)))
    folios = sorted({o["folio"] for o in obras} | set(folios_exp))
    for folio in folios:
        if not re.fullmatch(r"[A-Za-z0-9]+", folio):
            fallar(f"obras: folio con caracteres inesperados {folio!r}")
    print(f"   {len(obras)} obras, {len(folios_exp)} expedientes, {len(folios)} folios distintos")

    def por_folio(folio):
        for tipo in ("proyecto", "expediente"):
            try:
                datos = get_json(f"{OBRAS}/api/srft/{tipo}/{folio}")
            except RuntimeError as e:
                if "404" in str(e):
                    print(f"   (sin {tipo} para {folio})")
                    continue
                raise
            escribir_json(api / tipo / f"{folio}.json", datos, "obras", tipo)

    en_paralelo(folios, por_folio)

    # Páginas de expedientes
    def reescribir_exp(html: str, donde: str) -> str:
        html = reemplazar(html, 'href="/static/tablero.css"', 'href="../static/tablero.css"', donde, 1)
        html = reemplazar(html, 'href="/">Volver', 'href="../index.html">Volver', donde, 1)
        html = re.sub(r'href="/expedientes/([A-Za-z0-9]+)"', r'href="\1.html"', html)
        html = html.replace('href="/expedientes/"', 'href="./"')
        html = re.sub(r'href="/api/srft/(expediente|proyecto)/([A-Za-z0-9]+)"', r'href="../api/srft/\1/\2.json"', html)
        html = inyectar_shim(html, "../../", "obras", donde)
        sin_rutas_absolutas(html, donde)
        return html

    escribir(destino / "expedientes" / "index.html", reescribir_exp(lista, "obras/expedientes/index.html"))
    for folio in folios_exp:
        pagina = get_texto(f"{OBRAS}/expedientes/{folio}")
        escribir(destino / "expedientes" / f"{folio}.html", reescribir_exp(pagina, f"obras/expedientes/{folio}.html"))
    CONTEOS["obras"]["paginas de expedientes"] = len(folios_exp) + 1

    # Tablero
    html = get_texto(f"{OBRAS}/")
    html = reemplazar(html, '"/static/', '"static/', "obras/index.html")
    html = reemplazar(html, 'href="/expedientes/"', 'href="expedientes/"', "obras/index.html", 1)
    html = reemplazar(html, 'href="/sistema/"', 'href="sistema/"', "obras/index.html", 1)
    html = reemplazar(html, 'href="/api/srft/resumen"', 'href="api/srft/resumen.json"', "obras/index.html", 1)
    html = inyectar_shim(html, "../", "obras", "obras/index.html")
    sin_rutas_absolutas(html, "obras/index.html")
    escribir(destino / "index.html", html)
    escribir(destino / "static" / "tablero.css", get(f"{OBRAS}/static/tablero.css"))
    js = get_texto(f"{OBRAS}/static/tablero.js")
    js = reemplazar(js, "Conectado al backend original", "Datos exportados del backend original", "obras/static/tablero.js", 1)
    escribir(destino / "static" / "tablero.js", js)

    # Landing de la interfaz original (el inicio de sesión y la edición necesitan backend)
    origen = REPO / "obra-publica-srft" / "original"
    sistema = destino / "sistema"
    sistema.mkdir(parents=True)
    for nombre in ("main.js",):
        shutil.copy2(origen / nombre, sistema / nombre)
    for carpeta in ("css", "js"):
        shutil.copytree(origen / carpeta, sistema / carpeta)
    texto = (origen / "index.html").read_text(encoding="utf-8")
    texto = reemplazar(texto, 'href="/expedientes/"', 'href="../expedientes/"', "obras/sistema/index.html", 1)
    texto = reemplazar(texto, 'href="/" target="_self"', 'href="../index.html" target="_self"', "obras/sistema/index.html", 1)
    texto = inyectar_shim(texto, "../../", "obras", "obras/sistema/index.html")
    sin_rutas_absolutas(texto, "obras/sistema/index.html")
    escribir(sistema / "index.html", texto)


# -------------------------------------------------------------------- sismos
MAGNITUDES = ["4.0", "4.5", "5.0", "6.0", "7.0"]
VARIANTES = ["corregida", "dw_original"]
ORIGENES = ["independientes", "todas", "aportadas"]
ENDPOINTS_SISMOS = ["resumen", "diagnostico", "serie", "cobertura", "histograma/delta_magnitud",
                    "histograma/distancia_km", "dispersion", "eventos", "concordancia", "discrepancias",
                    "solo/usgs", "solo/ssn"]
COORDENADAS = {"lat_ssn", "lon_ssn", "lat_usgs", "lon_usgs"}


def compactar_eventos(datos: dict) -> dict:
    """Los eventos van como columnas + filas (sin repetir los nombres) y con las coordenadas
    a 3 decimales (unos 100 m, de sobra para un mapa de México). No se descarta ningún evento
    ni ningún campo que use app.js; estatico.js los reconstruye con su forma original."""
    eventos = datos["eventos"]
    cols = list(eventos[0].keys()) if eventos else []
    for e in eventos:
        if list(e.keys()) != cols:
            fallar("sismos: los eventos no comparten las mismas columnas")
    filas = [[round(e[c], 3) if c in COORDENADAS and e[c] is not None else e[c] for c in cols] for e in eventos]
    return {"total": datos["total"], "limite": datos["limite"], "cols": cols, "filas": filas}


def exportar_sismos() -> None:
    print("== Sismos")
    destino = SITIO / "sismos"
    api = destino / "api"
    html = get_texto(f"{SISMOS}/")
    for valor in MAGNITUDES + VARIANTES + ORIGENES:
        if valor not in html:
            fallar(f"sismos: la página no ofrece la opción {valor!r}; actualizar las listas de exportar.py")

    # Último año con datos (el tablero usa por defecto el año en curso, que puede estar vacío)
    serie = get_json(f"{SISMOS}/api/serie?desde=1900&hasta=2100&mag_min=4.0&origen=todas")
    hasta = max(f["anio"] for f in serie if f["pares"] or f["eventos_ssn"] or f["eventos_usgs"])
    print(f"   rango fijo: 1900-{hasta}")

    def uno(t):
        endpoint, mag, variante, origen = t
        q = urllib.parse.urlencode({"desde": 1900, "hasta": hasta, "mag_min": mag, "variante": variante, "origen": origen})
        datos = get_json(f"{SISMOS}/api/{endpoint}?{q}")
        if endpoint == "eventos":
            datos = compactar_eventos(datos)
        escribir_json(api / endpoint / f"{mag}_{variante}_{origen}.json", datos, "sismos", endpoint)

    tareas = [(e, m, v, o) for e in ENDPOINTS_SISMOS for m in MAGNITUDES for v in VARIANTES for o in ORIGENES]
    en_paralelo(tareas, uno)
    print(f"   filtrados: {len(tareas)} archivos")

    escribir_json(api / "bitacora.json", get_json(f"{SISMOS}/api/bitacora"), "sismos", "bitacora")
    original = get_json(f"{SISMOS}/api/original")
    original["url_original"] = "original/vista.html"
    escribir_json(api / "original.json", original, "sismos", "original")

    # Página del tablero
    # El contenedor puede correr otra rama con enlaces extra (Norteamérica, demografía) que main no tiene
    html = re.sub(r'  <p><a href="/(?:norteamerica|demografia)/">[^\n]*</a></p>\n', "", html)
    html = reemplazar(html, '"/static/', '"static/', "sismos/index.html")
    html = reemplazar(html, 'href="/api/original"', 'href="api/original.json"', "sismos/index.html", 1)
    html = reemplazar(html, 'href="http://127.0.0.1:8094/"', 'href="original/vista.html"', "sismos/index.html", 1)
    html = reemplazar(html, '<input type="number" name="desde"',
                      '<input type="number" name="desde" disabled title="Fijo en la versión estática"', "sismos/index.html", 1)
    html = reemplazar(html, '<input type="number" name="hasta"',
                      '<input type="number" name="hasta" disabled title="Fijo en la versión estática"', "sismos/index.html", 1)
    html = re.sub(r'(name="hasta" disabled[^>]*? value=")\d{4}"', rf'\g<1>{hasta}"', html, count=1)
    html = reemplazar(html, "Los filtros acotan todo el tablero.",
                      f"Versión estática: el periodo queda fijo en 1900–{hasta} (cambiarlo necesita el backend). "
                      "Los demás filtros acotan todo el tablero.", "sismos/index.html", 1)
    html = inyectar_shim(html, "../", "sismos", "sismos/index.html")
    sin_rutas_absolutas(html, "sismos/index.html")
    escribir(destino / "index.html", html)
    copiar_estaticos(SISMOS, ["estilos.css", "comun.js"], destino / "static")
    js = get_texto(f"{SISMOS}/static/app.js")
    js = reemplazar(js, "o.url_original + '/'", "o.url_original", "sismos/static/app.js", 1)
    escribir(destino / "static" / "app.js", js)

    exportar_sismos_original(destino / "original")


NOTA_FORMULARIO = ('<div style="background:#eef3ff;border-bottom:1px solid #b9c8ee;padding:.4rem .8rem;'
                   'font:14px/1.4 system-ui,sans-serif;text-align:center">Captura de la vista predeterminada: '
                   'cambiar los parámetros del formulario necesita el backend (<code>./iniciar.sh</code>).</div>')
PAGINAS_ORIGINALES = {  # nombre en el servidor PHP -> archivo estático
    "std2.php": "std2.html", "std3.php": "std3.html", "sismos.php": "sismos.html", "sismo.php": "sismo.html",
    "aeconomica.php": "aeconomica.html", "datos_sismicos.php": "datos_sismicos.html",
    # El contenedor redirige std.php al tablero nuevo; la página original sigue disponible con este nombre.
    "std_mexico_legacy.php": "std.html",
}


def reescribir_original(html: str, donde: str) -> str:
    html = reemplazar_re(html, r'href="validacion\.php"', 'href="../index.html"', donde) if 'href="validacion.php"' in html else html
    html = re.sub(r"""(['"])(std|std2|std3|sismos|sismo|aeconomica|datos_sismicos)\.php(\?[^'"]*)?\1""",
                  lambda m: f"{m.group(1)}{m.group(2)}.html{m.group(1)}", html)
    restos = re.findall(r"""['"][^'"\s]*\.php\b[^'"\s]*['"]""", html)   # enlaces entrecomillados; los comentarios no importan
    if restos:
        fallar(f"{donde} conserva enlaces a PHP: {restos[:5]}")
    html = inyectar_shim(html, "../../", "sismos", donde)
    if "<form" in html:
        html, n = re.subn(r"(<body[^>]*>)", lambda m: m.group(1) + NOTA_FORMULARIO, html, count=1, flags=re.I)
        if n != 1:
            fallar(f"{donde}: no tiene <body>")
    sin_rutas_absolutas(html, donde)
    return html


def exportar_sismos_original(destino: Path) -> None:
    for servidor, estatico in PAGINAS_ORIGINALES.items():
        html = get_texto(f"{SISMOS_ORIGINAL}/{servidor}")
        if "<?php" in html:
            fallar(f"{servidor} llegó sin ejecutar")
        escribir(destino / estatico, reescribir_original(html, f"sismos/original/{estatico}"))
    # El menú no cambia entre ramas: se toma el del repositorio (el servidor sirve el de otra rama)
    menu = (REPO / "sismos-usgs" / "original" / "src" / "vista.html").read_text(encoding="utf-8")
    escribir(destino / "vista.html", reescribir_original(menu, "sismos/original/vista.html"))
    CONTEOS["sismos"]["paginas originales"] = len(PAGINAS_ORIGINALES) + 1


# ---------------------------------------------------------------------- inicio
def exportar_inicio() -> None:
    html = (PLANTILLAS / "index.html").read_text(encoding="utf-8").replace("{{FECHA}}", FECHA)
    escribir(SITIO / "index.html", html)
    shutil.copy2(PLANTILLAS / "estatico.js", SITIO / "estatico.js")
    escribir(SITIO / ".nojekyll", "")


def resumen_final() -> None:
    print("\n== Archivos por endpoint")
    for sistema, endpoints in CONTEOS.items():
        for endpoint, n in endpoints.items():
            print(f"   {sistema:7} {endpoint:32} {n}")
    print("\n== Tamaño")
    total = 0
    for nombre in ("agua", "obras", "sismos"):
        t = tamano(SITIO / nombre)
        total += t
        print(f"   {nombre:7} {mb(t)}")
    print(f"   total   {mb(tamano(SITIO))}")
    grandes = sorted(((f.stat().st_size, f) for f in SITIO.rglob("*") if f.is_file()), reverse=True)[:5]
    print("   archivos más grandes:")
    for t, f in grandes:
        print(f"     {mb(t):>9}  {f.relative_to(SITIO)}")
        if t > 40e6:
            fallar(f"{f} supera 40 MB")
    manifiesto = {"fecha": FECHA, "archivos_por_endpoint": CONTEOS,
                  "bytes": {n: tamano(SITIO / n) for n in ("agua", "obras", "sismos")}}
    escribir_json(SITIO / "manifest.json", manifiesto)


def main() -> None:
    for nombre, url in (("sismos", SISMOS), ("agua", AGUA), ("obras", OBRAS), ("sismos original", SISMOS_ORIGINAL)):
        try:
            get(f"{url}/")
        except RuntimeError as e:
            fallar(f"{nombre} no responde en {url}: {e}. ¿Corriste ./iniciar.sh?")
    if SITIO.exists():
        shutil.rmtree(SITIO)
    SITIO.mkdir(parents=True)
    exportar_agua()
    exportar_obras()
    exportar_sismos()
    exportar_inicio()
    resumen_final()


if __name__ == "__main__":
    main()
