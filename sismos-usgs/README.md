# Sismos: validating the SSN catalog against USGS ComCat in the original data warehouse

## Run

On Windows, run `iniciar-docker.ps1` from the repository root; on Linux or macOS, run `./iniciar.sh`. Open http://127.0.0.1:8091 for the validation dashboard and http://127.0.0.1:8094 for the original paper interface.

To run this system entirely in Docker from this directory:

```sh
docker compose up -d --build
docker compose logs -f etl
```

The web app and original interface wait for the ETL to finish successfully. The `etl`, `staging`, and `dw` schemas are initialized when the volume is created. The original `public` schema is loaded once from the original project's SQL scripts. To reload everything, run `FORZAR_ETL=1 docker compose up etl`. Original versions are documented in [`../PROCEDENCIA_ORIGINALES.md`](../PROCEDENCIA_ORIGINALES.md).

## Data flow

```mermaid
flowchart LR
  A[USGS ComCat: FDSN API] --> B[Python validation]
  S[Paper DW: SSN SQL] --> B
  B --> C[staging]
  C --> D[dw: SSN ↔ USGS cross-match]
  S --> O[public: original DW]
  D --> E[public.fact_cruce_usgs]
  O --> E
  D --> G[API and validation dashboard]
  E --> H[Connected original PHP frontend]
```

The original DW retains its keys: `dim_sismos`, `dim_tiempo`, `dim_zonas`, `dim_economia`, and `fact_impacto_sismos_imputed`. The new `public.fact_cruce_usgs` fact references `public.dim_sismos` and `public.dim_tiempo` through foreign keys. In the original model, each earthquake has its own time row (`id_tiempo = id_sismo`). `public.dim_fuente_sismo` records both sources with their citations and DOI.

The match is calculated in `dw` by `dw.fn_emparejar` and is stored with two date variants:

- `corregida`: the reconstructed UTC instant used for analysis.
- `dw_original`: the timestamp as stored in the paper's DW, retained for diagnosis.

A match requires close times (±30 seconds), distance (100 km), and magnitude (|ΔM| ≤ 1). Before 1964, the tolerances are ±120 seconds and 250 km because historical catalogs round their values. The assignment is one-to-one.

USGS earthquakes without an SSN counterpart remain in `dw`. No rows are fabricated in `public.dim_sismos`.

## Connected original interface

The `original` service runs the paper's PHP frontend with PHP 8.2 and Apache against the same database. Local changes are marked with the `fuentes-alternas` comment:

- `config_local.php` reads credentials from the environment. The original pages had hard-coded, inconsistent credentials, including a `localhost` connection in `datos_sismicos.php`.
- Navigation links pointed to pages absent from the repository (`mexico.php`, `poblacion.php`, `riesgo.php`, and `resultado_final.php`). They now point to `vista.html`, `std2.php`, and `std.php`; the last broken destination was removed.
- `sismos.php` and `datos_sismicos.php` show whether ComCat confirms each earthquake, along with its magnitude and epicenter distance. `sismos.php` also counts confirmed events on the map.
- `index.php` redirects to the `vista.html` menu, and `validacion.php` opens the validation dashboard.
- Economic maps now match entities by name. `std3.php` looked up the INEGI key in `dim_economia.entidad`, which does not contain it (Aguascalientes = 5797), and returned no results. `aeconomica.php` compared names without accents and omitted nine states, including Mexico City. `std3.php` now colors by quantiles of the selected indicator (four entities per color), since its fixed 10,000–1,000,000 scale put almost every state in the same red range. `aeconomica.php` uses quintiles instead of five equal-width ranges, which previously left almost all states in the first color because Mexico City is far above the rest; it also formats legend values correctly.
- `sismos.php` and `sismo.php` used CARTO basemaps, which now require an API key and display “API KEY REQUIRED” tiles. They now use OpenStreetMap, already used by other original pages.

The dashboard's `/api/original` endpoint returns counts from both the original DW and the integrated cross-match.

## Sources

U.S. Geological Survey. (2017). *Advanced National Seismic System (ANSS) Comprehensive Catalog* [dataset]. U.S. Geological Survey. https://doi.org/10.5066/F7MS3QZH

Villa Vargas, J. M., Hurtado Avilés, G., & Climent Hernández, J. A. (2026). Cuando México tiembla: la historia contada por los datos. *AZCATL Revista de Divulgación de la Ciencia, la Ingeniería y la Innovación, 4*(6), 28–33. https://doi.org/10.24275/AZC2026E1004

The USGS is queried through the FDSN API (`https://earthquake.usgs.gov/fdsnws/event/1/`). The pipeline uses the paper's Mexico bounding rectangle, starting in 1900, with M ≥ 3.5. Downloads are split into blocks of no more than 20,000 events per query. Closed year blocks are stored in `datos/usgs/`; the current year is downloaded again for each load.

The SSN SQL files come from commit `8569667` of the original repository and are stored in `datos/ssn/`. Their SHA-256 hashes are in [`../evidencia/verificacion.json`](../evidencia/verificacion.json).

## Verified results

- The original DW is complete: 319,592 earthquakes, 319,592 time rows, 196,576 impact facts, 32 zones, and 32 economic records.
- Validation includes 315,497 SSN earthquakes and 24,994 USGS earthquakes.
- With corrected dates and independent solutions, there are 7,884 pairs. Median epicenter distance is 19.2 km and ΔM = −0.12 ± 0.27.
- `public.fact_cruce_usgs` contains 49,272 records with the corrected variant and 48,159 with the original variant. Each record references its original earthquake and time rows.

**Finding.** The DW combines the SSN's *local date* with *UTC time*. Earthquakes occurring from about 18:00 through 23:59 Mexico City time are assigned a date one day too early: 74,927 events (23.7%). For example, the M8.2 Tehuantepec earthquake appears on September 7, 2017, but occurred on September 8 at 04:49 UTC. ComCat confirms it as `us2000ahv0`, 36.4 km away. With the corrected date, the share of SSN earthquakes M ≥ 4.5 confirmed by USGS rises from 64.2% to 83.5%, counting all ComCat solutions.

## Limitations

- ComCat also republishes solutions from the SSN itself: network `UNM`, operated by the Institute of Geophysics at UNAM. These pairs match almost by construction. By default, the dashboard counts only solutions calculated by other networks.
- A pair means two networks recorded the same event. It does not by itself validate the SSN magnitude: scales differ (Mw, mb, ML), and differences are reported by magnitude type.
- The bounding rectangle includes parts of the southern United States, Guatemala, and the ocean. It uses the paper's filter rather than official polygons.
- The SSN catalog being validated is the paper's DW version (through April 2025), not the current SSN catalog.
- The basemap and frontend libraries require Internet access. The figures come from the local database.