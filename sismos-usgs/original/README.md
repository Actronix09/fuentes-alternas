# Sistema de visualización de datos sísmicos de México

> Traducción al español del README incluido con el proyecto original; se conservan el código, los créditos y la licencia.

## Descripción

Este proyecto es un sistema de visualización diseñado para facilitar el análisis de la actividad sísmica en México. Combina PHP, JavaScript, Docker y PostgreSQL para ofrecer una plataforma interactiva que visualiza datos sísmicos del Servicio Sismológico Nacional (SSN) y del Instituto Nacional de Estadística y Geografía (INEGI).

## Tecnologías utilizadas

- **PHP**: lenguaje de programación del lado del servidor para desarrollo web.
- **JavaScript**: código del lado del cliente para las funciones interactivas.
- **Docker**: plataforma de contenedores que simplifica el despliegue y la administración de aplicaciones.
- **PostgreSQL**: sistema gestor relacional de código abierto para almacenar los datos sísmicos.
- **Datos del SSN**: información proporcionada por el Servicio Sismológico Nacional.
- **Datos del INEGI**: estadísticas relacionadas con información geográfica y demográfica.

## Instalación

Para empezar, sigue estos pasos:

1. Clona el repositorio:

   ```bash
   git clone https://github.com/gabrielhuav/DWSismos.git
   cd DWSismos
   ```

2. Construye e inicia los contenedores de Docker:

   ```bash
   docker-compose up -d
   ```

3. Configura la base de datos PostgreSQL:
   - Asegúrate de que PostgreSQL esté activo y configurado correctamente.
   - Crea una base de datos para la aplicación.

4. Importa los datos necesarios:
   - Sigue las instrucciones de la carpeta `data/` para importar datos del SSN y del INEGI.

## Uso

Cuando termine la instalación, abre `http://localhost:your_port` en el navegador. Sustituye `your_port` por el puerto indicado en el archivo `docker-compose.yml`.

## Fuentes de datos

- **Servicio Sismológico Nacional (SSN)**: proporciona datos de actividad sísmica en México.
- **Instituto Nacional de Estadística y Geografía (INEGI)**: proporciona información estadística geográfica y demográfica.

## Contribuciones

Las contribuciones son bienvenidas. Sigue estos pasos:

1. Haz un fork del repositorio.
2. Crea una rama (`git checkout -b feature-branch`).
3. Realiza tus cambios y crea un commit (`git commit -m 'Add new feature'`).
4. Sube la rama (`git push origin feature-branch`).
5. Abre una solicitud de cambios.

## Licencia

Este proyecto se distribuye bajo la Licencia MIT. Consulta el archivo [LICENSE](LICENSE).

## Citar este trabajo

Si utiliza este repositorio en su trabajo, por favor cite el artículo asociado:

- DOI: 10.24275/AZC2026E1004
- Enlace: https://doi.org/10.24275/AZC2026E1004

BibTeX sugerido:

```bibtex
@article{Villa Vargas_Hurtado Avilés_Climent Hernández_2026, title={Cuando México tiembla: la historia contada por los datos}, volume={4}, url={https://azcatl.azc.uam.mx/index.php/azcatl/article/view/75}, DOI={10.24275/AZC2026E1004}, abstractNote={&amp;lt;p&amp;gt;Los sismos son un fenómeno natural impredecible y con un alto impacto. En México, el Servicio Sismológico Nacional genera información detallada de los sismos ocurridos en el país. Aunque valiosa, esta información no siempre es fácil de comprender debido al nivel técnico. Este trabajo propone un sistema que transforma la información sísmica en representaciones visuales, lo que facilita el análisis; adicionalmente, puede relacionar información sísmica con información demográfica y económica del Instituto Nacional de Estadística y Geografía para realizar análisis más amplios. Para garantizar el acceso a este sistema, se utilizan tecnologías abiertas y distribución libre a todos los usuarios interesados.&amp;lt;span class=&amp;quot;Apple-converted-space&amp;quot;&amp;gt; &amp;lt;/span&amp;gt;&amp;lt;/p&amp;gt;}, number={6}, journal={AZCATL Revista de Divulgación en Ciencias, Ingeniería e Innovación }, author={Villa Vargas, José Manuel and Hurtado Avilés, Gabriel and Climent Hernández, José Antonio}, year={2026}, month={mar.}, pages={28–33} }
```