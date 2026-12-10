# Avanti Insights local

Instalador para executar o Avanti Insights AI e o Backend Insights no computador,
com integrações reais e acesso pelo localhost. Suporta Windows, macOS e Linux.
Frontend, API, PostgreSQL, Redis, workers e scheduler ficam locais. As chamadas de
IA, Hub, S3, Slack e outros serviços usam as configurações privadas do backend.

O repositório do instalador é público; os aplicativos e as credenciais continuam
privados. Não existe modo de demonstração. O setup instala as dependências locais,
clona os dois projetos e só inicia os serviços depois de validar o arquivo privado
`sources/backend/.env`.

## Começar com um agente de IA

O computador precisa ter um agente de IA para programação com acesso ao terminal
e aos arquivos locais, acesso à internet, permissão para usar
os repositórios privados Avanti indicados em `sources.lock` e acesso seguro às
configurações de integração do backend. Git, Docker, Docker Compose, Python e Node
não precisam estar instalados previamente. A instalação pode solicitar confirmação
do sistema, autorização de administrador, login GitHub ou reinicialização.

Copie este pedido para uma conversa **local** do agente, com acesso ao terminal
deste computador:

> Instale e configure o Avanti Insights neste computador até a interface local
> estar pronta para uso com as integrações reais. Trabalhe com a maior autonomia
> possível: identifique Windows, macOS ou Linux, escolha e execute os passos
> apropriados e verifique o resultado. Peça minha interação somente quando uma
> etapa depender de mim, como autenticação, confirmação do sistema, permissão de
> administrador, configuração privada ou reinicialização. Para as demais etapas,
> execute o trabalho e informe o progresso em português, de forma breve. Instale
> Git, se estiver ausente, pelo gerenciador oficial do sistema e confirme que o
> comando funciona.
>
> Antes de clonar os aplicativos, confira se `git config --global user.name` e
> `git config --global user.email` já estão definidos. Preserve qualquer valor
> existente. Se algum estiver ausente, explique que esses dados identificam a
> autoria dos commits feitos neste computador e não servem para autenticar no
> GitHub; pergunte somente o valor que falta e execute o comando correspondente,
> substituindo o texto entre aspas pelo valor que eu informar:
>
> - `git config --global user.name "Nome informado pelo usuário"`
> - `git config --global user.email "email informado pelo usuário"`
>
> Nunca configure esses exemplos literalmente. Se eu preferir não configurar
> agora, continue a instalação e avise que commits futuros podem exigir essa
> configuração.
>
> No macOS, se o Git estiver ausente, execute `/usr/bin/xcode-select --install`
> pelas ferramentas locais do agente. Não me peça para abrir o Terminal nem copiar
> comandos. Oriente-me apenas a confirmar a instalação das Xcode Command Line
> Tools na janela do macOS. Continue acompanhando até `git` funcionar. O aplicativo
> Xcode completo não é necessário.
>
> Escolha uma pasta permanente, fora de pastas sincronizadas com iCloud Drive
> (inclusive ~/Documents e ~/Desktop), OneDrive ou Dropbox, e execute
> `git clone https://github.com/avanti/insights-local.git`. Entre nela e leia
> `README.md` e `AGENTS.md`. Se já existir uma instalação, use a mesma pasta e
> preserve código, banco, senhas e alterações locais. Use o clone completo do
> instalador.
>
> Execute `.\scripts\local.ps1 setup` no Windows ou
> `bash scripts/local.sh setup` no macOS/Linux. Os scripts devem instalar as
> dependências e clonar os aplicativos privados. Quando o setup informar que
> falta `sources/backend/.env`, pare antes de iniciar qualquer serviço de backend.
> Oriente-me a copiar `sources/backend/.env.example` para `sources/backend/.env`
> e preencher os valores privados localmente, usando o canal seguro da Avanti.
> Não peça que eu envie, cole ou dite chaves, senhas ou o conteúdo desse arquivo
> no chat. Não leia nem imprima os valores. Depois que eu confirmar que o arquivo
> foi preenchido, execute setup novamente. Se faltarem configurações, mostre apenas
> os nomes das variáveis necessárias.
>
> Não instale AWS CLI, não abra login da AWS e não consulte AWS Secrets Manager.
> As credenciais AWS usadas pelo backend durante a execução ficam no arquivo
> privado `sources/backend/.env`; não são credenciais do instalador. No macOS,
> use o fluxo Homebrew para as instalações. Não abra páginas para baixar Docker
> nem peça que eu monte DMGs ou arraste aplicativos.
>
> Conduza o login GitHub pelo navegador quando necessário. Use um terminal
> interativo para iniciar o login. Nunca peça senha, código MFA, token ou
> chave de API no chat. Se algo falhar, consulte o erro original e os diagnósticos
> locais antes de me orientar: `.local/setup-progress.txt` e, no macOS,
> `.local/install-macos.log`. Não contorne uma rejeição da revisão automática.
>
> Após a instalação, execute `doctor`. Confirme a interface, o login, a sessão,
> os dois workers e a conexão autenticada ao Hub. Abra `.local/access.txt` no
> editor para eu consultar meu acesso, sem mostrar a senha no chat. Abra o
> localhost no navegador e verifique o login com as ferramentas disponíveis.
> Não execute análises pagas apenas para concluir a instalação.
>
> Se você for o Claude Code, instale as skills de trabalho da Avanti depois do
> `doctor`, executando você mesmo os comandos do prompt da seção "Skills do
> Claude Code" do README; não me peça para abrir o terminal. Se o repositório
> `avanti/skills` não estiver acessível, avise e conclua a instalação sem elas.
>
> Ao terminar, mostre o link do localhost, os caminhos do frontend e do backend
> registrados em `.local/projects.json` e as integrações que ainda exigem
> configuração.

A pasta da instalação deve ser permanente, fora de `/tmp` e de diretórios
temporários, e fora de pastas sincronizadas (iCloud Drive, OneDrive, Dropbox).
Se houver reinicialização ou interrupção, diga **continuar** na mesma conversa.
Depois de criar o `.env`, execute setup novamente na mesma pasta. Os
scripts preservam o banco, o primeiro acesso e os checkouts existentes, inclusive
código modificado localmente.

## Arquivo privado do backend

O setup clona o backend antes de solicitar as configurações privadas. Se
`sources/backend/.env` não existir, a execução para nesse ponto e não inicia os
serviços. Copie o exemplo que vem no repositório privado do backend:

- macOS/Linux: `cp sources/backend/.env.example sources/backend/.env`
- Windows PowerShell: `Copy-Item sources/backend/.env.example sources/backend/.env`

Preencha o `.env` localmente com os valores fornecidos pela Avanti por um canal
seguro. Não use chats de assistentes de IA para transportar segredos. A proteção do arquivo
é aplicada pelo launcher: permissão `600` em macOS/Linux e ACLs restritas no
Windows. O próprio repositório também ignora arquivos `.env`.

O setup valida estas variáveis antes de gerar a configuração e iniciar os
serviços:

- `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`;
- `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_S3_BUCKET`;
- `SLACK_BOT_TOKEN`, `MARKETING_HUB_API_KEY`;
- `GA4_CREDENTIALS_PRIVATE_KEY_B64`, `GA4_CREDENTIALS_KEY_ID` e
  `GA4_CREDENTIALS_SERVICE_TOKEN`.

Se Merchant MCP ou Jobber MCP estiver habilitado, informe o endpoint e, quando
exigida, a autenticação correspondente. GitHub MCP habilitado também exige as
três variáveis `GITHUB_CREDENTIALS_*`. O setup informa apenas nomes de variáveis
ausentes ou incompletas. Google Sheets é opcional e não é requisito para esta
instalação.

As credenciais AWS listadas são usadas pela aplicação em runtime para integração
com S3 e outros recursos configurados. A pessoa não precisa ter AWS CLI, fazer
login AWS, ter permissão de Secrets Manager nem fornecer credenciais AWS ao
instalador.

O script gera `.local/backend.env` e `.local/frontend.env`, distribuindo as
configurações necessárias a cada aplicativo. Hub, AWS e credenciais de
descriptografia ficam somente no backend. Chaves usadas por rotas do Next.js
ficam no servidor do frontend, sem prefixo `NEXT_PUBLIC_`. Os endereços de banco,
Redis, backend, frontend e CORS são sempre locais. Senhas de banco, sessão, token
interno e usuário inicial são gerados localmente e preservados em setups futuros.

O Hub usa `https://100.55.149.93.nip.io` com verificação TLS. É possível alterar
o endpoint para esta instalação em `.local/integrations.override.env`, usando
`.env.example` como referência. O setup verifica uma chamada autenticada somente
depois que os serviços estão prontos: `GET /api/customers`. A resposta é
descartada e não são iniciadas análises.

O uso das integrações reais pode consumir créditos de IA e armazenamento S3.
Histórico e agendamentos ficam no banco local. Tarefas agendadas podem executar
quando o scheduler voltar a iniciar; desative tarefas Review de exemplo para que
não acionem integrações reais. O instalador não cria conexões de clientes no Hub
nem provisiona serviços externos.

## Sistemas e dependências

- **Windows:** PowerShell 5.1 ou posterior, virtualização habilitada e App
  Installer/`winget`. O script instala Git, GitHub CLI e Docker Desktop e prepara
  WSL quando necessário. Os termos do Docker e a reinicialização precisam ser
  confirmados localmente quando solicitados.
- **macOS:** versão compatível com Docker Desktop e Homebrew. As Command Line
  Tools da Apple são instaladas quando necessárias; elas fornecem o Git. O script
  prepara Homebrew, instala GitHub CLI e Docker Desktop por Brew e acompanha a
  primeira abertura do Docker. Não é necessário instalar o Xcode completo.
- **Linux:** instalação automática em Ubuntu, Debian e Fedora. Docker Engine,
  Compose e utilitários são instalados pelo gerenciador do sistema. Outras
  distribuições precisam preparar dependências manualmente.

O primeiro build baixa bibliotecas e navegadores e pode levar vários minutos.
No macOS, a senha de administrador deve ser informada na janela local. O helper
`macos-askpass.sh` é exclusivo do sudo; não o execute separadamente nem capture
sua saída. Cancelar uma janela preserva a preparação.

Referências: [Docker Compose](https://docs.docker.com/compose/install/),
[Docker Windows](https://docs.docker.com/desktop/setup/install/windows-install/),
[Docker macOS](https://docs.docker.com/desktop/setup/install/mac-install/),
[Docker Linux](https://docs.docker.com/engine/install/) e
[Homebrew](https://docs.brew.sh/Installation).

## Comandos e manutenção

macOS/Linux:

```bash
bash scripts/local.sh setup
bash scripts/local.sh doctor
bash scripts/local.sh start
bash scripts/local.sh stop
bash scripts/local.sh status
bash scripts/local.sh check-front
```

Windows:

```powershell
.\scripts\local.ps1 setup
.\scripts\local.ps1 doctor
.\scripts\local.ps1 start
.\scripts\local.ps1 stop
.\scripts\local.ps1 status
.\scripts\local.ps1 check-front
```

- `setup` instala dependências, clona os aplicativos, espera o `.env`, configura
  e inicia. Se faltar o arquivo, crie-o como indicado e execute setup novamente.
  Os caminhos absolutos dos aplicativos ficam em `.local/projects.json`.
- `start` valida que o `.env` existe e reutiliza a configuração privada existente.
- `stop` para somente esta stack e preserva volumes e arquivos.
- `status` mostra os serviços e o endereço local.
- `doctor` verifica Compose, sessão local, workers e acesso autenticado ao Hub; não
  dispara análises. Também mostra a memória do computador e do Docker e avisa
  sobre memória baixa, outro frontend ligado, instalação em pasta sincronizada
  (iCloud, OneDrive) e cópias de sincronização (`arquivo 2.py`) nos aplicativos.
- `check-front [all|lint|types|build]` verifica o frontend antes do PR: pausa a
  interface e os workers, roda lint e build (ou só a parte pedida) em um
  container à parte com limite de memória e liga tudo de novo. A interface fica
  fora do ar por alguns minutos. O limite padrão é 4096 MB; para mudar, defina
  `INSIGHTS_CHECK_MEMORY_MB`.

### Memória

O ambiente inteiro (frontend em modo de desenvolvimento, API, dois workers,
scheduler, banco e Redis) usa perto de 3 GB parado dentro do Docker, e o worker
roda uma análise por vez. Com 8 GB de memória no computador, o macOS fica no
limite: feche programas pesados, mantenha uma única instalação ligada e
verifique o frontend só com `check-front`. Rodar build ou `tsc` junto com o
frontend ligado, ou dois frontends ao mesmo tempo, fez o Docker encerrar o
frontend por falta de memória. O recomendado são 16 GB.

Instale fora de pastas sincronizadas com iCloud Drive (incluindo ~/Documents e
~/Desktop quando sincronizadas), OneDrive ou Dropbox; por exemplo, `~/Avanti` no
macOS ou `C:\Avanti` no Windows.

No Bash, use `--root`, `--port`, `--api-port`, `--no-browser` e
`--non-interactive`. No Windows, os equivalentes são `-Root`, `-Port`, `-ApiPort`,
`-NoBrowser` e `-NonInteractive`.
Portas mudam por setup. Não há opção de modo demo.

As configurações opcionais de ambiente são `INSIGHTS_DOCKER_CONTEXT`, para
selecionar um contexto Docker apenas nos comandos do instalador, e
`INSIGHTS_PROJECT_NAME`, para nomear esta stack (use o mesmo nome ao iniciar ou
parar). Não é necessário configurar perfil AWS.

## Acesso e alterações no código

A interface padrão fica em `http://localhost:3000` e a API em
`http://localhost:8000`. O administrador local é `admin@example.com`; a senha
aleatória fica em `.local/access.txt`. Esse usuário tem permissões locais para
utilizar os objetivos. Para usar dados reais, vincule um cliente local a um
cliente do Hub, como descrito em "Avanti Hub e cliente de teste" abaixo. O banco
não copia dados de produção.

No primeiro preparo do banco, o instalador executa uma vez o seeder do Review App
incluído no backend fixado em `sources.lock`. Ele preenche o banco local com
clientes, históricos e resumos sintéticos, sem chamar serviços externos. A senha
das contas sintéticas é a mesma do administrador local; `.local/access.txt`
indica onde consultar a lista de usuários. As tarefas agendadas de exemplo ficam
inativas para não disparar análises reais.

O backend cria rotinas automáticas por cliente (Radar de mercado, Pulse e
Performance do site), que usam IA e o Hub reais. No banco local, o bootstrap cria
essas rotinas pausadas antes de o scheduler iniciar, inclusive em bancos já
existentes que recebem um backend mais novo. Rotinas que já existem não são
alteradas; ative-as na tela de agendamentos quando precisar. Alertas de status
VTEX no Slack (`VTEX_STATUS_SLACK_ENABLED`) e a geração automática de novidades
(`NEWS_AUTOGEN_ENABLED`) ficam desligados, a menos que `sources/backend/.env`
defina `true`.

O frontend roda Next.js em desenvolvimento com `sources/frontend` montado e
observação por polling. Mudanças em componentes e estilos recarregam a página sem
reiniciar containers. O backend monta `sources/backend/app` e usa Uvicorn com
reload/polling. No Docker Desktop, a sincronização pode levar alguns segundos.

Código de tarefas Celery já carregadas exige reiniciar `worker` e
`playwright_worker`; dependências e Dockerfiles exigem reconstrução. Reinicie
apenas o serviço afetado e preserve o banco. Não execute `down -v`.

`sources.lock` fixa versões aprovadas para novos clones. Setup não faz pull,
reset ou checkout em repositórios já instalados. Checkouts alterados ou em outra
branch são reutilizados, preservando o trabalho local. Atualizar `sources.lock`
exige validar novamente a combinação dos aplicativos.

## Skills do Claude Code

Quem usa o Claude Code tem quatro skills que conduzem o trabalho nos aplicativos
seguindo as regras do `AGENTS.md`. Elas ficam no repositório privado
`avanti/skills` e chegam pelo plugin `insights-local`, do marketplace
`avanti-skills`.

| Comando | Quando usar |
| --- | --- |
| `/insights-local:iniciar-trabalho <branch>` | Começar uma tarefa: atualiza a `develop`, cria a branch e sobe o ambiente |
| `/insights-local:retomar-trabalho [branch ou PR]` | Continuar, numa conversa nova, uma tarefa já começada |
| `/insights-local:finalizar-trabalho [com merge]` | Entregar: verificações, code review e PR contra a `develop`; merge só com `com merge` |
| `/insights-local:ambiente [sintoma]` | Diagnosticar o ambiente local quando algo não sobe ou não abre |

Não é preciso digitar o comando: o Claude também usa a skill quando o pedido
combina com ela, como "quero começar uma tarefa no frontend" ou "pode abrir o PR".
O merge continua exigindo autorização explícita.

### Instalar

Ninguém precisa abrir o terminal: quem instala é o próprio Claude. Quem instalou
o Insights Local pelo prompt acima já recebeu as skills. Quem instalou antes
delas pode abrir uma conversa do Claude Code na pasta do `insights-local` e
colar este prompt:

> Instale as skills do Claude Code para o Insights Local, seguindo a seção
> "Skills do Claude Code" do README. Antes, atualize este repositório conforme o
> `AGENTS.md`.
>
> Confirme que o Git acessa o repositório privado `avanti/skills` com
> `git ls-remote https://github.com/avanti/skills.git`. Se pedir senha ou falhar,
> execute `gh auth setup-git` e tente de novo; se o GitHub CLI não estiver
> logado, conduza o login pelo navegador em um terminal interativo. Nunca peça
> senha, código ou token no chat.
>
> Depois execute, pelas suas ferramentas:
> `claude plugin marketplace add avanti/skills` (se `avanti-skills` ainda não
> aparecer em `claude plugin marketplace list`) e
> `claude plugin install insights-local@avanti-skills --scope local`.
> Se o comando `claude` não existir no terminal, me peça apenas para digitar
> `/plugin install insights-local@avanti-skills` nesta conversa.
>
> Confira o resultado com `claude plugin list`. Ao terminar, me diga para abrir
> uma conversa nova, mostre os quatro comandos das skills e explique em uma
> frase quando usar cada um.

Se o Claude Code perguntar se confia na pasta ou se quer instalar o marketplace
`avanti-skills`, aceite: é o repositório de skills da Avanti.

### Atualizar

As atualizações são automáticas: o Claude Code confere o marketplace durante as
conversas e baixa uma versão nova do plugin quando ela é publicada. Para buscar
na hora, peça ao Claude:

> Atualize as skills do Insights Local com
> `claude plugin marketplace update avanti-skills` e
> `claude plugin update insights-local@avanti-skills`, e me diga para abrir uma
> conversa nova.

Outros agentes, como Codex e Cursor, não usam essas skills. Para eles, as regras
continuam no `AGENTS.md`, que vale com ou sem o plugin.

### Remover o plugin

Remover o plugin ou o marketplace (`claude plugin uninstall` ou
`claude plugin marketplace remove`) também apaga as entradas do
`.claude/settings.json`, que é compartilhado pelo repositório. Se esse arquivo
aparecer alterado depois disso, peça ao Claude para restaurá-lo com
`git restore .claude/settings.json` e não faça commit da mudança: sem essas
entradas, o Claude Code deixa de oferecer e atualizar as skills para todos.

## Avanti Hub e cliente de teste

O Avanti Hub é a aplicação da Avanti que cadastra os clientes e as plataformas
conectadas a cada um, como GA4, Google Ads, VTEX, Search Console, Merchant
Center, GitHub e Jobber. Os objetivos do Insights buscam os dados dessas
plataformas pelo Hub: o backend consulta o Hub com `MARKETING_HUB_API_KEY`, e o
frontend passa sempre pelo backend, nunca chama o Hub direto. No GA4, o Hub
também controla o limite de consultas por cliente, o cache e a cota que todos
os ambientes dividem.

A instalação local usa o Hub real. Banco e clientes são locais, mas qualquer
consulta feita por um objetivo lê dados reais e consome a cota real.

### Vincular um cliente do Insights a um cliente do Hub

Cada cliente do Insights se liga a um cliente do Hub pelo campo "Cliente do
Hub". Sem esse vínculo, os objetivos não encontram as plataformas do cliente.
Os clientes sintéticos criados pelo seed apontam para identificadores que não
existem no Hub, por isso a página deles mostra que o cliente vinculado não foi
encontrado.

1. Entre na interface local com o administrador (`admin@example.com`).
2. Em Clientes, clique em "Novo cliente", ou abra um cliente existente e clique
   em "Editar Cliente".
3. No campo "Cliente do Hub", escolha o cliente correspondente. "Nenhum" desfaz
   o vínculo.
4. Salve. A página do cliente passa a mostrar as plataformas conectadas no Hub.

### Cliente para testes: Avanti

No Hub, o cliente Avanti (`avanti`) é da própria agência e tem conexões de GA4,
GitHub, Jobber e VTEX. Use-o nos testes de desenvolvimento: crie um cliente
local, por exemplo "Avanti (teste)", e vincule-o ao cliente Avanti do Hub.

A conta VTEX não aparece entre as conexões do cliente: o Hub a lista à parte e
a liga ao cliente pelo slug (`avanti`). Ela foi cadastrada como teste e o nome
indica que está sem credencial, então as consultas VTEX desse cliente podem
falhar. Se isso acontecer, combine com a equipe uma conta VTEX que funcione.

Ele não tem Google Ads, Search Console, Merchant Center nem Meta. Para testar
essas plataformas, combine com a equipe qual cliente real pode ser usado
e lembre que as consultas usam os dados e a cota desse cliente. As conexões do
Hub podem mudar; a página do cliente local mostra as atuais depois do vínculo.
