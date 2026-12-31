Um backup é uma cópia de tudo o que o D-cubby precisa para voltar depois de um disco com defeito ou de um servidor perdido. Os backups são configurados no servidor pelo administrador dele e depois agendados e acompanhados em **Configurações → Backups** por proprietários e administradores.

## O que há em um backup

- **O banco de dados:** os detalhes de cada arquivo, as etiquetas, as pastas inteligentes, os usuários, os grupos e as configurações feitas no app.
- **Os arquivos armazenados:** os originais de tudo o que está na biblioteca.
- **As configurações do servidor** (senhas, chaves, a licença e a autoridade de certificação), **criptografadas** com a frase secreta do backup.

Os backups ficam em uma pasta no servidor, de preferência em um segundo disco, um disco USB ou um compartilhamento de rede (NAS), para que um único disco com defeito não leve os dois. Depois do primeiro backup, cada um copia apenas os arquivos novos, então os backups seguintes são rápidos.

## Configurar os backups (no servidor)

```
dcubby backup setup
```

Isso pede a pasta de backup e a **frase secreta do backup**. Depois, para manter também uma cópia em outro lugar (um bucket compatível com S3, como AWS S3, Cloudflare R2, Backblaze B2 ou Wasabi):

```
dcubby backup offsite
```

Um backup no servidor não sobrevive a um incêndio, uma inundação ou um roubo; a cópia externa sobrevive.

## A frase secreta do backup

As configurações de cada backup são criptografadas com a frase secreta escolhida na configuração. **Guarde-a em segurança, longe do servidor**, em um gerenciador de senhas ou no papel. Se ela for perdida, ninguém consegue abrir as configurações dos seus backups, e não há como redefini-la. A biblioteca em si (banco de dados e arquivos) ainda poderia ser restaurada, mas as configurações do servidor teriam que ser refeitas.

O banco de dados e os arquivos de um backup não são criptografados, então mantenha a pasta de backup e o bucket privados.

## Agendamento e histórico (no app)

Em **Configurações → Backups**:

- **Fazer backup agora** inicia um backup.
- **Agendamento:** faz o backup automaticamente uma vez por dia em um horário escolhido, e você escolhe quantos backups manter. Os mais antigos são removidos após cada backup, na pasta e na cópia externa.
- **Status** mostra o último e o próximo backup e a cópia externa.
- **Histórico** lista os backups recentes, inclusive os que falharam, com o que cada um copiou. Um arquivo que não corresponde mais à sua soma de verificação é informado ali.

## Restaurar

A restauração é feita no servidor, que pergunta antes de mudar qualquer coisa:

- `dcubby backup list` lista os backups (`--offsite` para os que estão no bucket).
- `dcubby restore` recoloca o mais recente, ou `dcubby restore BACKUP` um específico. Acrescente `--offsite` para baixá-lo antes do bucket.
- Em um servidor novo, acrescente `--with-settings` para restaurar também as configurações do servidor; ele pede a frase secreta do backup.
- Para mover a biblioteca para outro armazenamento (do disco do servidor para um bucket, de volta, ou para outro bucket ou fornecedor), configure primeiro o novo armazenamento e depois acrescente `--migrate-storage`. Os arquivos são copiados para lá a partir do backup; o armazenamento antigo não é esvaziado.
