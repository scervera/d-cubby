Isto vale só quando o D-cubby roda em uma rede privada sem nome de domínio (um endereço como `https://dcubby.local` ou `https://10.0.0.5`). Servidores com um nome de domínio público usam um certificado em que todos os computadores já confiam, e não há nada a fazer.

## Por que isso é necessário

O D-cubby criptografa todas as conexões com HTTPS. Na internet, uma autoridade de certificação pública garante o certificado de um site. Um servidor na sua própria rede não tem um nome público para ser garantido, então o D-cubby executa a **própria autoridade de certificação** e cria seus certificados com ela.

Seus computadores ainda não conhecem essa autoridade. Até que cada um confie nela, os navegadores mostram um aviso, e o Finder, o Explorador de Arquivos do Windows e o app para Mac recusam a conexão. Você confia nela **uma vez por computador, telefone ou tablet**. Isso continua valendo depois de atualizações e reinicializações, e quando o endereço IP do servidor muda, porque o D-cubby mantém a mesma autoridade.

## Confiar nele em um computador

1. Nesse computador, abra a página de confiança do servidor: `http://` seguido do endereço do servidor e de `/trust`, por exemplo `http://dcubby.local/trust`. (Se você já entrou aqui, [esta é a página de confiança](/trust).)
2. Clique em **Baixar o certificado**.
3. **Confira a impressão digital.** A página mostra a impressão digital SHA-256 do certificado. Antes de confiar nele, compare-a com a que o administrador vê no servidor com `dcubby ca-cert`. Se forem diferentes, não o instale: outro equipamento na rede pode estar se passando pelo servidor.
4. Instale-o:
   - **Mac:** abra o `dcubby-ca.crt` baixado; o Acesso às Chaves o adiciona (escolha **Sistema** se perguntar). Clique duas vezes em **Caddy Local Authority**, abra **Confiança**, ajuste **Ao usar este certificado** para **Sempre Confiar**, feche a janela e digite sua senha.
   - **Windows:** abra o `dcubby-ca.crt`, escolha **Instalar Certificado**, depois **Máquina Local**, depois **Colocar todos os certificados no repositório a seguir**, escolha **Autoridades de Certificação Raiz Confiáveis** e conclua.
   - **iPhone e iPad:** abra a página de confiança no Safari, baixe o certificado e permita o perfil. Em **Ajustes**, abra **Perfil Transferido** e instale-o. Depois vá em **Ajustes → Geral → Sobre → Ajustes de Confiança de Certificados** e ative-o.
5. Abra o D-cubby com `https://` e o endereço dele. Reinicie o navegador se o aviso continuar.

O [app para Mac](/help/mac-app) pode fazer isso por você: quando não consegue se conectar por causa do certificado, ele oferece **Confiar neste servidor…** (Trust This Server…), mostra a impressão digital para você comparar e pede a senha do seu Mac.

## Use o endereço certo

O certificado é feito para o endereço escolhido quando o D-cubby foi instalado, como `dcubby.local`. Use exatamente esse endereço nos navegadores, no Finder, no Windows e no app para Mac. Outro nome ou um endereço IP diferente não vai corresponder, e você receberá um aviso de certificado mesmo em um computador que confia na autoridade.

## Para administradores

- `dcubby ca-cert` no servidor salva o certificado em um arquivo e mostra a impressão digital dele.
- `dcubby reconfigure` muda o endereço. O endereço antigo continua no certificado, então os computadores que o usam continuam funcionando, e os computadores que já confiam na autoridade não precisam confiar de novo.
- Os backups incluem a autoridade de certificação (nas configurações criptografadas), então um servidor restaurado com as configurações mantém a mesma.
