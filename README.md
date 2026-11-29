# Flutter Deploy Kit

Kit de linha de comando para preparar e empacotar projetos Flutter para publicação.

Hoje o foco é **Android** (`APK` e `App Bundle`), com suporte a projetos
convencionais e monorepos. O objetivo é centralizar o que normalmente fica
espalhado em scripts soltos: diagnóstico do ambiente, configuração por projeto
e geração de artefatos em um diretório previsível.

## Requisitos

- macOS ou Linux
- Bash 3.2+ (o Bash padrão do macOS já serve)
- [Flutter](https://flutter.dev) e `dart` no `PATH`
- `git`
- Opcional: `shellcheck` (usado pelo lint)

## Instalação

Clone o repositório e coloque o binário no `PATH`:

```bash
git clone <url-do-repositorio> flutter-deploy-kit

# Opção 1: symlink em um diretório que já está no PATH
ln -s "$PWD/flutter-deploy-kit/bin/flutter-deploy" /usr/local/bin/flutter-deploy

# Opção 2: adicionar bin/ ao PATH
export PATH="$PATH:$PWD/flutter-deploy-kit/bin"
```

O CLI resolve symlinks, então funciona normalmente instalado via `ln -s`.

Confirme a instalação:

```bash
flutter-deploy version
```

## Uso rápido

Dentro de um projeto Flutter:

```bash
flutter-deploy doctor        # verifica o ambiente
flutter-deploy init          # cria .flutter-deploy/config
flutter-deploy build android # menu interativo de build
```

## Comandos

### `flutter-deploy init`

Cria o arquivo de configuração do projeto em `.flutter-deploy/config`.

- Funciona na raiz de um projeto Flutter (com `pubspec.yaml`).
- Funciona também na raiz de um monorepo (com `apps/`).
- Não sobrescreve uma configuração existente.

### `flutter-deploy doctor`

Diagnostica o ambiente e o projeto:

- ferramentas obrigatórias (`flutter`, `dart`, `git`);
- ferramentas opcionais (`ruby`, `fastlane`, `keytool`, `adb`);
- Xcode (apenas no macOS);
- Android SDK (`ANDROID_HOME`, `ANDROID_SDK_ROOT` ou caminho padrão);
- presença de `pubspec.yaml` e dos diretórios `android/` e `ios/`.

Retorna código de saída diferente de zero quando há falhas.

### `flutter-deploy build android`

Detecta o app Flutter e gera os artefatos Android.

```bash
flutter-deploy build android                # menu interativo
flutter-deploy build android --apk          # apenas APK
flutter-deploy build android --aab          # apenas App Bundle
flutter-deploy build android --both         # APK + AAB
flutter-deploy build android --apk --dry-run
```

| Flag        | Descrição                                              |
| ----------- | ------------------------------------------------------ |
| `--apk`     | Gera `app-release.apk`                                 |
| `--aab`     | Gera `app-release.aab`                                 |
| `--both`    | Gera os dois                                           |
| `--dry-run` | Mostra o que seria executado, sem rodar o build        |

Sem uma flag de formato, o comando abre um menu interativo. Em ambientes sem
terminal (CI), informe `--apk`, `--aab` ou `--both`.

O fluxo executa `flutter pub get`, depois `flutter build`, e copia o resultado
para o diretório de saída.

### `flutter-deploy publish android`

Publica o App Bundle no Google Play usando [fastlane](https://fastlane.tools)
(`supply`). Requer `fastlane` instalado e uma service account configurada.

```bash
flutter-deploy publish android --dry-run
flutter-deploy publish android --track internal
flutter-deploy publish android --track production --yes
```

| Flag              | Descrição                                                       |
| ----------------- | --------------------------------------------------------------- |
| `--track <track>` | `internal`, `alpha`, `beta` ou `production`                     |
| `--aab <caminho>` | Usa um AAB específico (padrão: o último gerado em `dist/`)       |
| `--package <id>`  | Sobrescreve o `applicationId` detectado                         |
| `--dry-run`       | Mostra o comando do fastlane sem publicar                       |
| `--yes`, `-y`     | Publica sem confirmação (necessário em CI)                      |

O comando procura o AAB em `<OUTPUT_DIR>/<app>/android/aab/app-release.aab`
e, se não existir, em `build/app/outputs/bundle/release/app-release.aab`.

Antes de usar, o app precisa já existir no Google Play Console com pelo menos
um build enviado manualmente — é uma exigência da API do Google.

#### Configurando a service account

1. Crie uma service account no Google Cloud e habilite a **Google Play
   Developer API**.
2. Gere uma chave **JSON**.
3. Convide o e-mail da service account em **Play Console → Users and
   permissions**.
4. Aponte o kit para o arquivo, via config ou variável de ambiente:

```bash
# .flutter-deploy/config
PLAY_JSON_KEY="$HOME/.config/flutter-deploy/play-service-account.json"
```

```bash
# ou no ambiente (recomendado em CI)
export PLAY_STORE_JSON_KEY="/caminho/para/play-service-account.json"
```

A variável `PLAY_STORE_JSON_KEY` tem prioridade sobre o config.

### `flutter-deploy version`

Exibe a versão do kit.

### `flutter-deploy help`

Exibe a ajuda.

## Configuração

Arquivo: `.flutter-deploy/config` (na raiz do projeto).

```bash
# Diretório do app Flutter (útil em monorepos). Vazio = detectar automaticamente.
APP_DIR=""

# Diretório de saída dos artefatos, relativo à raiz do projeto.
OUTPUT_DIR="dist"

# applicationId do Android. Vazio = detectar do build.gradle.
ANDROID_PACKAGE=""

# Track padrão de publicação: internal, alpha, beta ou production.
ANDROID_TRACK="internal"

# Caminho para o JSON da service account do Google Play.
PLAY_JSON_KEY=""
```

| Chave             | Padrão       | Descrição                                                     |
| ----------------- | ------------ | ------------------------------------------------------------- |
| `APP_DIR`         | `""`         | Caminho do app Flutter. Vazio faz a detecção automática.      |
| `OUTPUT_DIR`      | `"dist"`     | Onde os artefatos são gravados, relativo à raiz do projeto.   |
| `ANDROID_PACKAGE` | `""`         | `applicationId` do app. Vazio detecta do `build.gradle`.      |
| `ANDROID_TRACK`   | `"internal"` | Track padrão de publicação no Google Play.                    |
| `PLAY_JSON_KEY`   | `""`         | Caminho do JSON da service account do Google Play.            |

O arquivo é lido por um parser restrito: **não é executado como shell**. Não
armazene segredos nele.

## Monorepos

O `build` procura apps em `apps/*` que tenham `pubspec.yaml` e `android/`.

- **Um app encontrado:** usa automaticamente.
- **Vários apps encontrados:** o build para e pede para definir `APP_DIR`.

```bash
flutter-deploy init   # na raiz do monorepo
```

Se houver um único app, o `init` já preenche `APP_DIR`. Com vários, edite:

```bash
APP_DIR="apps/app_b"
```

## Saída dos artefatos

```text
<OUTPUT_DIR>/<app>/android/
├── apk/app-release.apk
└── aab/app-release.aab
```

Exemplo com os padrões:

```text
dist/meu_app/android/apk/app-release.apk
dist/meu_app/android/aab/app-release.aab
```

## CI no Bitbucket Pipelines

Como o repositório fica no Bitbucket, use o **Bitbucket Pipelines**
(`bitbucket-pipelines.yml` na raiz) — não é necessário GitHub Actions.

Exemplo rodando lint e publicação no track `internal`:

```yaml
image: atlassian/default-image:4

pipelines:
  branches:
    main:
      - step:
          name: Lint
          script:
            - bash scripts/lint.sh
      - step:
          name: Publicar no Google Play
          deployment: staging
          script:
            - export PLAY_STORE_JSON_KEY="$BITBUCKET_PIPELINES_PLAY_JSON_KEY"
            - flutter-deploy build android --aab
            - flutter-deploy publish android --track internal --yes
```

Guarde o JSON da service account em **Repository settings → Repository
variables** como uma variável protegida/marcada, e não no repositório.

## Desenvolvimento

Verificação de sintaxe e lint (usa `shellcheck` se estiver instalado):

```bash
bash scripts/lint.sh
```

Estrutura do projeto:

```text
bin/flutter-deploy   # entrypoint do CLI
lib/core.sh          # mensagens, helpers e config
lib/init.sh          # comando init
lib/doctor.sh        # comando doctor
lib/build.sh         # comando build
lib/publish.sh       # comando publish (fastlane supply)
scripts/lint.sh      # lint
```

## Limitações atuais

- Apenas Android. iOS está no roadmap.
- Publicação apenas no Google Play (App Store ainda não).
- Os artefatos usam o nome padrão do Flutter (`app-release.*`); versionamento
  no nome do arquivo ainda não é feito.
- O `publish` envia apenas o binário; metadados, screenshots e changelogs do
  fastlane não são gerenciados pelo kit.
