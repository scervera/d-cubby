As entregas pela rede permitem que as pessoas copiem arquivos para o D-cubby a partir do próprio computador, diretamente pelo **Finder** (Mac), pelo **Explorador de Arquivos do Windows** ou pelo **Cyberduck**, sem abrir o D-cubby. A pasta de entrega aparece como uma unidade de rede. O D-cubby importa cada arquivo e o atribui à pessoa que o entregou.

Por trás disso há o WebDAV, uma forma padrão de compartilhar pastas pela web, em um endereço seguro (HTTPS): normalmente o do próprio D-cubby, ou um endereço separado para as pastas de entrega configurado pelo seu administrador. Use sempre o endereço mostrado em **Como se conectar**.

## O que você precisa

- **O D-cubby precisa usar HTTPS.** Os apps enviam sua senha a cada requisição, por isso as entregas são recusadas em HTTP simples. Se o servidor usa HTTP simples, um administrador pode mudar isso executando `dcubby reconfigure` no servidor.
- **Em uma rede privada,** cada computador precisa antes [confiar no certificado deste servidor](/help/trusting-the-server), uma única vez. Até lá, o Finder e o Windows recusam a conexão.
- **Um proprietário ou administrador ativa as entregas** em uma [pasta monitorada](/help/watched-folders) (veja abaixo).
- **Você precisa de uma [senha de app](/help/app-passwords)** e de permissão para entregar arquivos nessa pasta. Leitores nunca podem entregar arquivos.

## Ativar as entregas em uma pasta (proprietários e administradores)

1. Abra **Configurações → Pastas monitoradas** e clique no botão de engrenagem da pasta (**Editar a pasta**).
2. Marque **Permitir entregas pela rede**.
3. Em **Quem pode entregar arquivos**, escolha **Todos que podem enviar arquivos** (editores, administradores e proprietários) ou **Somente membros destes grupos** e marque os grupos.
4. Salve. A pasta passa a mostrar o selo **Entrega pela rede**, e o painel **Como se conectar** mostra o endereço a usar, como `https://dam.example.org/dav/photo-inbox/`.

O endereço vem do nome da pasta quando ela é criada e não muda se a pasta for renomeada. As entregas só funcionam enquanto a pasta estiver ativa; pausá-la pausa as entregas.

## Conectar pelo seu computador

Peça a um administrador o endereço da pasta (ou copie-o em **Como se conectar**, se você puder abrir Pastas monitoradas). Depois:

| App | Passos |
|-----|--------|
| **Mac (Finder)** | Escolha **Ir → Conectar ao Servidor…**, cole o endereço e clique em **Conectar**. Escolha **Usuário Registrado** (Registered User) e informe seu e-mail e a senha de app. |
| **Windows** | No Explorador de Arquivos, clique com o botão direito em **Este Computador** e escolha **Mapear unidade de rede…**. Cole o endereço, marque **Conectar usando credenciais diferentes** e informe seu e-mail e a senha de app. |
| **Cyberduck** | Clique em **Abrir conexão**, escolha **WebDAV (HTTPS)**, cole o endereço como servidor e informe seu e-mail e a senha de app. |

Conectar-se ao endereço sem o nome de uma pasta, como `https://dam.example.org/dav/`, lista todas as pastas em que você pode entregar arquivos. Com o app para Mac, o botão **Conectar no Finder** faz tudo isso por você.

Copie os arquivos para a pasta como faria com qualquer pasta. Você pode criar subpastas.

## O que acontece depois

- **Só os seus arquivos:** cada pessoa vê apenas os arquivos que entregou e que ainda não foram importados. As entregas dos outros não aparecem.
- **Importação:** a próxima verificação da pasta importa seus arquivos, ou na hora se um administrador clicar em **Verificar agora**. Um arquivo é importado quando fica cerca de 10 segundos sem mudar, então uma cópia ainda em andamento nunca é importada pela metade.
- **Depois eles saem da pasta de entrega:** depois de importado, o arquivo é removido da pasta de entrega e aparece na biblioteca, atribuído a você, com as etiquetas da pasta. É normal a pasta de entrega ficar vazia depois de um tempo.
- **Se a biblioteca já tem o arquivo,** mesmo com outro nome, ele não é adicionado de novo. Ele é removido da pasta de entrega, e o aviso **Já na biblioteca** na sua barra lateral mostra qual arquivo da biblioteca é. Limpe a lista para o aviso sumir; ele também some depois de 30 dias.
- **Se você reservou um documento** e entregar um arquivo com o nome dele, o arquivo vira a próxima versão do documento em vez de um arquivo separado. Veja [Versões de documentos](/help/document-versions).
- **Se algo não puder ser importado,** não é excluído: vai para uma pasta chamada **⚠️ Not imported** dentro da sua pasta de entrega, e o D-cubby mostra um aviso vermelho **Não importados** na barra lateral. Isso acontece com arquivos não aceitos ou danificados, e com documentos do Pages, Numbers, Keynote e Pixelmator que na verdade são pastas. Abra-os no app deles, escolha **Arquivo → Avançado → Alterar Tipo de Arquivo → Arquivo Único** (no Pixelmator, exporte um PSD) e entregue-os de novo. Tire o antigo da pasta, ou exclua-o, para o aviso sumir. Proprietários e administradores veem os de todos na página **Pastas monitoradas**.
- **Arquivos ocultos** que o seu computador cria sozinho (`.DS_Store`, arquivos `._`, `Thumbs.db`, `desktop.ini`, arquivos `~$` do Office) são aceitos para que a cópia não falhe e depois ignorados e limpos.
- As **Notificações** da pasta listam cada entrega e cada uma que foi recusada (senha errada, pessoa sem permissão, arquivo grande demais).

## Limites

- Arquivos maiores que o **Tamanho máximo de arquivo** da pasta são recusados antes de serem enviados.
- O D-cubby recusa uma entrega que deixaria menos de 2 GB livres no servidor.
- Depois de 10 senhas erradas para um e-mail em 15 minutos, ou 20 de um mesmo computador em 5 minutos, os acessos a partir dele são recusados por alguns minutos.
- Se o D-cubby estiver atrás do proxy da Cloudflare sem um endereço separado para as pastas de entrega, arquivos acima de 100 MB são recusados. Através de um Cloudflare Tunnel, são sempre recusados.

## Se algo não funcionar

- **A senha é recusada:** use uma senha de app, não a senha da sua conta, com o e-mail que você usa para entrar. Verifique se ela não foi revogada (uma mudança de senha revoga todas) e se você tem permissão para entregar arquivos nesta pasta.
- **O Mac ou o Windows avisa sobre o certificado ou não conecta:** o computador ainda não confia no certificado deste servidor. Veja [Confiando no certificado deste servidor](/help/trusting-the-server). Use exatamente o endereço mostrado em Como se conectar.
- **"Network drops need HTTPS" ao marcar a caixa:** o servidor usa HTTP simples; veja O que você precisa.
- **O Windows não consegue mapear a unidade:** o serviço **WebClient** precisa estar em execução (Serviços → WebClient → Iniciar, tipo de inicialização Automático).
- **O Windows recusa arquivos acima de cerca de 50 MB:** esse é um limite do próprio Windows. Um administrador pode aumentá-lo em `FileSizeLimitInBytes`, em `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WebClient\Parameters` (até `4294967295`), e reiniciar o serviço WebClient. O Cyberduck não tem esse limite.
- **Arquivos acima de 100 MB falham (erro 413):** o D-cubby está atrás do proxy da Cloudflare, que recusa arquivos maiores. Um administrador pode dar às pastas de entrega um endereço próprio com `dcubby reconfigure` no servidor. Depois, conecte-se de novo com o novo endereço mostrado em **Como se conectar**. Através de um Cloudflare Tunnel não existe esse endereço: envie arquivos grandes pelo app web ou pelo app para Mac.
