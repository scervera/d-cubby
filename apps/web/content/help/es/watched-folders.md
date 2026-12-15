Una carpeta vigilada es una carpeta del servidor que D-cubby revisa según una programación. Los archivos nuevos que se colocan en ella se importan automáticamente a la biblioteca, con las etiquetas que elijas. Sirve para archivos que llegan al propio servidor: la carpeta de salida de un escáner, una carpeta de subida de una cámara, una carpeta compartida en una unidad de red (NAS) o una unidad USB.

Las carpetas vigiladas las gestionan los propietarios y administradores, en **Configuración → Carpetas vigiladas**.

## 1. Conectar la carpeta en el servidor

D-cubby se ejecuta en contenedores y solo puede ver las carpetas que le conectas. En el servidor, ejecuta:

```
dcubby watchers
```

Elige o crea una carpeta. Se comparte con D-cubby en modo de solo lectura, con un nombre corto, y aparece en D-cubby en `/watched`, por ejemplo `/watched/inbox`.

Consejo: conecta una carpeta principal una sola vez. Las subcarpetas que crees después dentro de ella aparecen enseguida en D-cubby, sin volver a ejecutar `dcubby watchers`.

## 2. Añadirla en D-cubby

1. Abre **Configuración → Carpetas vigiladas** y haz clic en **Añadir carpeta**.
2. En **Carpeta**, elige la carpeta conectada o una de sus subcarpetas.
3. Elige cada cuánto escanearla (**Escanear cada**), el **Tamaño máximo de archivo** y las **Etiquetas para los archivos importados** (separadas por comas).
4. Deja **Activa** marcada y haz clic en **Añadir carpeta**.

## 3. Colocar archivos en ella

Cada escaneo importa los archivos nuevos. Los originales se quedan donde están; D-cubby recuerda lo que importó, así que nada se importa dos veces. Los archivos que aún se están escribiendo se dejan para el siguiente escaneo.

Cada carpeta muestra cuándo se escaneó por última vez y cuándo será el próximo escaneo, cuántos archivos importó y los posibles errores. Usa:

- **Escanear ahora** para importar de inmediato.
- **Historial de escaneos** para ver qué encontró e importó cada escaneo.
- **Notificaciones** para los problemas, como un archivo que no se pudo importar.
- **Pausar la vigilancia** para dejar de escanear durante un tiempo, y **Quitar carpeta** para dejar de hacerlo definitivamente. Quitar una carpeta no elimina los archivos ya importados.

Si una carpeta muestra **No se puede leer**, D-cubby no puede acceder a la ruta: comprueba que el disco o el recurso de red está montado en el servidor y que la carpeta sigue existiendo.

## Dejar que otros dejen archivos en ella

Edita la carpeta y marca **Permitir dejar archivos por la red**. Así, las personas pueden copiar archivos en ella desde Finder, el Explorador de archivos de Windows o Cyberduck, iniciando sesión con una [contraseña de app](/help/app-passwords). Los archivos dejados se importan a nombre de quien los dejó y después se quitan de la carpeta de entrega. Consulta [Entrega por red](/help/network-drops).
