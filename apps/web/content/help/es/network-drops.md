La entrega por red permite copiar archivos a D-cubby desde tu propia computadora, directamente desde **Finder** (Mac), el **Explorador de archivos de Windows** o **Cyberduck**, sin abrir D-cubby. La carpeta de entrega aparece como una unidad de red. D-cubby importa cada archivo y se lo atribuye a la persona que lo dejó.

Por detrás se usa WebDAV, una forma estándar de compartir carpetas por la web, en una dirección segura (HTTPS): normalmente la del propio D-cubby, o una dirección aparte para las carpetas de entrega que haya configurado tu administrador. Usa siempre la dirección que aparece en **Cómo conectarse**.

## Qué necesitas

- **D-cubby debe usar HTTPS.** Las apps envían tu contraseña con cada solicitud, así que las entregas se rechazan por HTTP simple. Si el servidor usa HTTP simple, un administrador puede cambiarlo ejecutando `dcubby reconfigure` en el servidor.
- **En una red privada,** cada computadora debe antes [confiar en el certificado de este servidor](/help/trusting-the-server), una sola vez. Mientras no lo haga, Finder y Windows se niegan a conectarse.
- **Un propietario o administrador activa las entregas** en una [carpeta vigilada](/help/watched-folders) (más abajo).
- **Necesitas una [contraseña de app](/help/app-passwords)** y permiso para dejar archivos en esa carpeta. Los lectores nunca pueden dejar archivos.

## Activar las entregas en una carpeta (propietarios y administradores)

1. Abre **Configuración → Carpetas vigiladas** y haz clic en el botón de engranaje de la carpeta (**Editar la carpeta**).
2. Marca **Permitir dejar archivos por la red**.
3. En **Quién puede dejar archivos**, elige **Todos los que pueden subir archivos** (editores, administradores y propietarios) o **Solo los miembros de estos grupos**, y marca los grupos.
4. Guarda. La carpeta muestra una insignia **Entrega por red**, y su panel **Cómo conectarse** muestra la dirección que hay que usar, por ejemplo `https://dam.example.org/dav/photo-inbox/`.

La dirección sale del nombre de la carpeta cuando se crea y no cambia si la carpeta se renombra. Las entregas solo funcionan mientras la carpeta está activa; si la pausas, se pausan las entregas.

## Conectar desde tu computadora

Pide a un administrador la dirección de la carpeta (o cópiala de **Cómo conectarse** si puedes abrir Carpetas vigiladas). Después:

| App | Pasos |
|-----|-------|
| **Mac (Finder)** | Elige **Ir → Conectarse al servidor…**, pega la dirección y haz clic en **Conectar**. Elige **Usuario registrado** e introduce tu correo electrónico y tu contraseña de app. |
| **Windows** | En el Explorador de archivos, haz clic con el botón derecho en **Este equipo** y elige **Conectar a unidad de red…**. Pega la dirección, marca **Conectar con otras credenciales** e introduce tu correo electrónico y tu contraseña de app. |
| **Cyberduck** | Haz clic en **Abrir conexión**, elige **WebDAV (HTTPS)**, pega la dirección como servidor e introduce tu correo electrónico y tu contraseña de app. |

Si te conectas a la dirección sin nombre de carpeta, como `https://dam.example.org/dav/`, verás todas las carpetas en las que puedes dejar archivos. Con la app para Mac, **Conectar en Finder** hace todo esto por ti.

Copia los archivos a la carpeta como en cualquier otra carpeta. Puedes crear subcarpetas.

## Qué ocurre después

- **Solo tus propios archivos:** cada persona ve únicamente los archivos que dejó y que aún no se han importado. Las entregas de los demás no aparecen.
- **Importación:** el siguiente escaneo de la carpeta importa tus archivos, o de inmediato si un administrador hace clic en **Escanear ahora**. Un archivo se importa cuando lleva unos 10 segundos sin cambios, de modo que una copia en curso nunca se importa a medias.
- **Después salen de la carpeta de entrega:** una vez importado, el archivo se quita de la carpeta de entrega y aparece en la biblioteca, atribuido a ti y con las etiquetas de la carpeta. Es normal que pasado un rato la carpeta de entrega esté vacía.
- **Si la biblioteca ya tiene el archivo,** aunque sea con otro nombre, no se añade de nuevo. Se quita de la carpeta de entrega, y el aviso **Ya en la biblioteca** de tu barra lateral muestra qué archivo de la biblioteca es. Vacía la lista para quitar el aviso; también desaparece a los 30 días.
- **Si tienes un documento reservado** y dejas un archivo con su mismo nombre, el archivo pasa a ser la siguiente versión del documento en lugar de un archivo aparte. Consulta [Versiones de documentos](/help/document-versions).
- **Si algo no se puede importar,** no se borra: pasa a una carpeta llamada **⚠️ Not imported** dentro de tu carpeta de entrega, y D-cubby muestra un aviso rojo **No importados** en la barra lateral. Ocurre con archivos no admitidos o dañados, y con documentos de Pages, Numbers, Keynote y Pixelmator que en realidad son carpetas. Ábrelos en su app, elige **Archivo → Avanzado → Cambiar tipo de archivo → Archivo único** (en Pixelmator, exporta un PSD) y vuelve a dejarlos. Saca el anterior de la carpeta, o elimínalo, para quitar el aviso. Los propietarios y administradores ven los de todos en la página **Carpetas vigiladas**.
- **Los archivos ocultos** que tu computadora añade por su cuenta (`.DS_Store`, archivos `._`, `Thumbs.db`, `desktop.ini`, los archivos `~$` de Office) se aceptan para que la copia no falle, y luego se ignoran y se limpian.
- Las **Notificaciones** de la carpeta muestran cada entrega y cada una rechazada (una contraseña incorrecta, alguien sin permiso, un archivo demasiado grande).

## Límites

- Los archivos mayores que el **Tamaño máximo** de la carpeta se rechazan antes de subirse.
- D-cubby rechaza una entrega que dejaría menos de 2 GB libres en el servidor.
- Tras 10 contraseñas incorrectas para un mismo correo en 15 minutos, o 20 desde una misma computadora en 5 minutos, se rechazan los inicios de sesión desde ella durante unos minutos.
- Si D-cubby está detrás del proxy de Cloudflare sin una dirección aparte para las carpetas de entrega, se rechazan los archivos de más de 100 MB. A través de un Cloudflare Tunnel, se rechazan siempre.

## Si algo no funciona

- **Se rechaza la contraseña:** usa una contraseña de app, no la de tu cuenta, con el correo con el que inicias sesión. Comprueba que no se haya revocado (cambiar la contraseña las revoca todas) y que tienes permiso para dejar archivos en esta carpeta.
- **El Mac o Windows avisa del certificado, o no se conecta:** la computadora aún no confía en el certificado de este servidor. Consulta [Confiar en el certificado de este servidor](/help/trusting-the-server). Usa exactamente la dirección que aparece en Cómo conectarse.
- **"Network drops need HTTPS" al marcar la casilla:** el servidor usa HTTP simple; consulta Qué necesitas.
- **Windows no puede conectar la unidad:** el servicio **Cliente web** (WebClient) debe estar en ejecución (Servicios → Cliente web → Iniciar, tipo de inicio Automático).
- **Windows rechaza archivos de más de unos 50 MB:** es un límite del propio Windows. Un administrador puede aumentar `FileSizeLimitInBytes` en `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (hasta `4294967295`) y reiniciar el servicio Cliente web. Cyberduck no tiene ese límite.
- **Fallan los archivos de más de 100 MB (error 413):** D-cubby está detrás del proxy de Cloudflare, que rechaza archivos más grandes. Un administrador puede dar a las carpetas de entrega su propia dirección con `dcubby reconfigure` en el servidor. Después, vuelve a conectarte con la nueva dirección de **Cómo conectarse**. A través de un Cloudflare Tunnel no existe esa dirección: sube los archivos grandes en la app web o en la app para Mac.
