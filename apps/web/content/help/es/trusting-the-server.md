Esto solo se aplica cuando D-cubby funciona en una red privada sin nombre de dominio (una dirección como `https://dcubby.local` o `https://10.0.0.5`). Los servidores con un nombre de dominio público usan un certificado en el que todas las computadoras ya confían, y no hay nada que hacer.

## Por qué hace falta

D-cubby cifra todas las conexiones con HTTPS. En internet, una autoridad de certificación pública avala el certificado de un sitio. Un servidor de tu propia red no tiene un nombre público que una autoridad pueda avalar, así que D-cubby ejecuta su **propia autoridad de certificación** y crea con ella sus certificados.

Tus computadoras aún no conocen esa autoridad. Hasta que cada una confíe en ella, los navegadores muestran una advertencia, y Finder, el Explorador de archivos de Windows y la app para Mac se niegan a conectarse. Se confía en ella **una vez por computadora, teléfono o tableta**. Sigue funcionando tras las actualizaciones y los reinicios, y cuando cambia la dirección IP del servidor, porque D-cubby conserva la misma autoridad.

## Confiar en ella en una computadora

1. En esa computadora, abre la página de confianza del servidor: `http://` seguido de la dirección del servidor y `/trust`, por ejemplo `http://dcubby.local/trust`. (Si has iniciado sesión aquí, [esta es la página de confianza](/trust).)
2. Haz clic en **Descargar el certificado**.
3. **Comprueba la huella digital.** La página muestra la huella digital SHA-256 del certificado. Antes de confiar en él, compárala con la que tu administrador ve en el servidor con `dcubby ca-cert`. Si son distintas, no lo instales: puede que algo más de la red se esté haciendo pasar por el servidor.
4. Instálalo:
   - **Mac:** abre el archivo descargado `dcubby-ca.crt`; Acceso a Llaveros (Keychain Access) lo añade (elige **Sistema** si te lo pregunta). Haz doble clic en **Caddy Local Authority**, abre **Confiar** y, en **Al usar este certificado**, elige **Confiar siempre**; luego cierra la ventana e introduce tu contraseña.
   - **Windows:** abre `dcubby-ca.crt`, elige **Instalar certificado**, luego **Equipo local**, luego **Colocar todos los certificados en el siguiente almacén**, elige **Entidades de certificación raíz de confianza** y termina.
   - **iPhone y iPad:** abre la página de confianza en Safari y descarga el certificado; luego permite el perfil. En **Ajustes**, abre **Perfil descargado** e instálalo. Después ve a **Ajustes → General → Información → Ajustes de confianza de certificados** y actívalo.
5. Abre D-cubby con `https://` y su dirección. Reinicia el navegador si sigue avisando.

La [app para Mac](/help/mac-app) puede hacerlo por ti: cuando no puede conectarse por el certificado, ofrece **Confiar en este servidor…**, muestra la huella digital para compararla y pide la contraseña de tu Mac.

## Usa la dirección correcta

El certificado se crea para la dirección elegida cuando se instaló D-cubby, como `dcubby.local`. Usa exactamente esa dirección en los navegadores, Finder, Windows y la app para Mac. Otro nombre o una dirección IP distinta no coincidirá, y verás una advertencia de certificado incluso en una computadora que confía en la autoridad.

## Para administradores

- `dcubby ca-cert` en el servidor guarda el certificado en un archivo e imprime su huella digital.
- `dcubby reconfigure` cambia la dirección. La dirección anterior se conserva en el certificado, así que las computadoras que la usan siguen funcionando, y las que ya confían en la autoridad no necesitan volver a hacerlo.
- Las copias de seguridad incluyen la autoridad de certificación (en su configuración cifrada), de modo que un servidor restaurado con su configuración conserva la misma.
