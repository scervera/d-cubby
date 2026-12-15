Uma pasta monitorada é uma pasta no servidor que o D-cubby verifica em intervalos regulares. Os arquivos novos colocados nela são importados automaticamente para a biblioteca, com as etiquetas que você escolher. Serve para arquivos que chegam ao próprio servidor: a pasta de saída de um scanner, uma pasta de envio de câmera, uma pasta compartilhada em uma unidade de rede (NAS) ou um disco USB.

As pastas monitoradas são gerenciadas por proprietários e administradores, em **Configurações → Pastas monitoradas**.

## 1. Conecte a pasta no servidor

O D-cubby roda em contêineres e só enxerga as pastas que você conecta a ele. No servidor, execute:

```
dcubby watchers
```

Escolha ou crie uma pasta. Ela é compartilhada com o D-cubby somente para leitura, com um nome curto, e aparece no D-cubby em `/watched`, por exemplo `/watched/inbox`.

Dica: conecte uma pasta principal uma vez. As subpastas que você criar dentro dela depois aparecem no D-cubby na hora, sem executar `dcubby watchers` de novo.

## 2. Adicione-a no D-cubby

1. Abra **Configurações → Pastas monitoradas** e clique em **Adicionar pasta**.
2. Em **Pasta**, escolha a pasta conectada ou uma das subpastas dela.
3. Escolha com que frequência verificá-la (**Verificar a cada**), o **Tamanho máximo de arquivo** e as **Etiquetas para arquivos importados** (separadas por vírgulas).
4. Deixe **Ativa** ligada e clique em **Adicionar pasta**.

## 3. Coloque arquivos nela

Cada verificação importa os arquivos novos. Os originais ficam onde estão; o D-cubby lembra o que importou, então nada é importado duas vezes. Os arquivos que ainda estão sendo gravados ficam para a próxima verificação.

Cada pasta mostra quando foi verificada pela última vez e quando será a próxima, quantos arquivos importou e quaisquer erros. Use:

- **Verificar agora** para importar na hora.
- **Histórico de verificações** para ver o que cada verificação encontrou e importou.
- **Notificações** para problemas, como um arquivo que não pôde ser importado.
- **Pausar o monitoramento** para parar de verificar por um tempo, e **Remover pasta** para parar de vez. Remover uma pasta não exclui os arquivos já importados.

Se uma pasta mostrar **Não é possível ler**, o D-cubby não consegue acessar o caminho: verifique se o disco ou o compartilhamento de rede está montado no servidor e se a pasta ainda existe.

## Deixe as pessoas entregarem arquivos nela

Edite a pasta e marque **Permitir entregas pela rede**. As pessoas poderão então copiar arquivos para ela pelo Finder, pelo Explorador de Arquivos do Windows ou pelo Cyberduck, entrando com uma [senha de app](/help/app-passwords). Os arquivos entregues são importados em nome de quem os entregou e depois removidos da pasta de entrega. Veja [Entregas pela rede](/help/network-drops).
