# Versión estática (GitHub Pages)

Publicamos los tres tableros en <https://actronix09.github.io/fuentes-alternas/> sin ningún servidor. Para lograrlo, exportamos una sola vez las respuestas de las APIs a archivos JSON y copiamos las páginas ya llenas de datos. No hay base de datos ni contenedores detrás: el sitio es solo lo que está en `pages/sitio/`.

## Cómo funciona

- `pages/exportar.py` pide (solo con GET) a los contenedores en marcha cada combinación de filtros que ofrece un tablero y guarda la respuesta en `pages/sitio/<sistema>/api/`.
- `pages/plantillas/estatico.js` se carga primero en cada página y hace que `fetch('/api/...')` lea esos archivos. Así no tocamos el código de los tableros. Cuando un filtro no se pudo exportar, lo aplica en el navegador:
  - Agua: `colonias` y `puntos` se exportan para toda la ciudad y se filtran por alcaldía.
  - Obras: el sector y el texto de búsqueda se filtran sobre las 59 obras, y los indicadores se recalculan.
- Todas las rutas son relativas, porque el sitio vive en un subdirectorio (`/fuentes-alternas/`).
- La exportación solo cambia el código copiado en unos pocos puntos (enlaces absolutos, una dirección local y un texto «Conectado al backend»). Cada cambio es un reemplazo explícito en `exportar.py` que falla si el texto ya no existe.

## Cómo regenerarla

```sh
./iniciar.sh                 # levanta los sistemas y carga los datos
python3 pages/exportar.py    # reconstruye pages/sitio/ (tarda unos minutos)
git add pages/sitio && git commit
```

Al llegar a `main` con cambios en `pages/sitio/`, el flujo `.github/workflows/pages.yml` la publica. También se puede lanzar a mano desde la pestaña *Actions*. Para probarla en local con el mismo subdirectorio:

```sh
mkdir /tmp/pub && ln -s "$PWD/pages/sitio" /tmp/pub/fuentes-alternas
cd /tmp/pub && python3 -m http.server 8765    # http://127.0.0.1:8765/fuentes-alternas/
```

## Qué funciona y qué no

| Función | Versión estática | Con backend |
|---|---|---|
| Tableros de agua, obras y sismos con sus indicadores, gráficas, mapas y tablas | ✔ | ✔ |
| Filtros de agua (tipo, periodo, alcaldía) | ✔ | ✔ |
| Filtros de obras (sector y búsqueda por nombre o folio) | ✔ | ✔ |
| Filtros de sismos (magnitud, fechas del SSN, soluciones del USGS) | ✔ | ✔ |
| Rango libre de años en sismos | ✘ (fijo: todo el catálogo) | ✔ |
| Mapa de puntos de agua al filtrar por alcaldía | ✔ (con la muestra de la ciudad: menos puntos) | ✔ |
| Interfaz original de agua: dashboard, mapa y vecindad | ✔ | ✔ |
| Consultas SPARQL del grafo de agua | ✘ | ✔ |
| Expedientes de obras y sus JSON | ✔ | ✔ |
| Inicio de sesión y edición en la interfaz original de obras | ✘ | ✔ |
| Páginas PHP de sismos con su vista predeterminada | ✔ | ✔ |
| Parámetros de las páginas PHP (año, magnitud, fecha, identificador) | ✘ | ✔ |
| Datos al día con la base | ✘ (los del día de la exportación) | ✔ |

Lo que no se puede hacer sin servidor lo avisamos en la propia página: una franja arriba con la fecha de la exportación, los campos de año deshabilitados en sismos, una nota en las capturas PHP con formulario y un mensaje claro («necesita el backend; corre `./iniciar.sh`») en SPARQL y en el inicio de sesión.

## Tamaño

La exportación guarda el JSON de cada combinación y ocupa unas decenas de MB. Los eventos del mapa de sismos van en columnas y con las coordenadas a tres decimales (unos 100 m), sin descartar ningún evento. `pages/sitio/manifest.json` lista cuántos archivos hay por endpoint.
