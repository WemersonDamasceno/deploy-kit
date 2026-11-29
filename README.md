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

Sem uma flag de formato, o comando abre um menu interativo. Em execuções sem
terminal, informe `--apk`, `--aab` ou `--both`.

O fluxo executa `flutter pub get`, depois `flutter build`, e copia o resultado
para o diretório de saída.

**Flavor e Dart Defines:** Configure `FLAVOR` (ex.: `production`) e
`DART_DEFINE_FROM_FILE` (ex.: `dart_define/secrets.json`) no
`.flutter-deploy/config` para aplicar `--flavor` e
`--dart-define-from-file` automaticamente nos builds Android e iOS.

### `flutter-deploy build ios`

Gera o IPA do iOS. **Requer macOS, Xcode e assinatura configurada** no projeto.

```bash
flutter-deploy build ios
flutter-deploy build ios --dry-run
```

O fluxo executa `flutter pub get` e `flutter build ipa --release`, e copia o
IPA de `build/ios/ipa/` para `<OUTPUT_DIR>/<app>/ios/ipa/`.

Com `FLAVOR` definido no config, o build usa `--flavor <value>` e o IPA
resultante tem o nome `<app>-<flavor>.ipa`.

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
| `--yes`, `-y`     | Publica sem pedir confirmação                                   |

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
# ou no ambiente (útil para não deixar o caminho fixo no config)
export PLAY_STORE_JSON_KEY="/caminho/para/play-service-account.json"
```

A variável `PLAY_STORE_JSON_KEY` tem prioridade sobre o config.

### `flutter-deploy publish ios`

Publica o IPA no TestFlight usando [fastlane](https://fastlane.tools)
(`pilot`). **Requer macOS** e uma App Store Connect API key.

```bash
flutter-deploy publish ios --dry-run
flutter-deploy publish ios
flutter-deploy publish ios --yes
```

| Flag                | Descrição                                                  |
| ------------------- | ---------------------------------------------------------- |
| `--ipa <caminho>`   | Usa um IPA específico (padrão: o último gerado em `dist/`)  |
| `--bundle-id <id>`  | Sobrescreve o bundle id detectado                          |
| `--dry-run`         | Mostra o comando do fastlane sem publicar                  |
| `--yes`, `-y`       | Publica sem pedir confirmação                              |

O bundle id é detectado do `ios/Runner.xcodeproj/project.pbxproj`.

O app precisa já existir no App Store Connect — o TestFlight não cria o
registro do app automaticamente.

#### Configurando a App Store Connect API key

1. Em **App Store Connect → Users and Access → Keys**, crie uma API key com
   acesso de **App Manager**.
2. Baixe o arquivo `.p8` (só pode ser baixado uma vez).
3. Anote o **Key ID** e o **Issuer ID**.
4. Configure via config ou ambiente:

```bash
# .flutter-deploy/config
ASC_KEY_ID="ABC123DEFG"
ASC_ISSUER_ID="00000000-0000-0000-0000-000000000000"
ASC_KEY_PATH="$HOME/.config/flutter-deploy/AuthKey_ABC123DEFG.p8"
```

```bash
# ou no ambiente (útil para não deixar os IDs fixos no config)
export APP_STORE_CONNECT_KEY_ID="ABC123DEFG"
export APP_STORE_CONNECT_ISSUER_ID="00000000-0000-0000-0000-000000000000"
export APP_STORE_CONNECT_KEY_PATH="/caminho/AuthKey_ABC123DEFG.p8"
```

Se você já tiver o JSON combinado da API key, aponte `ASC_API_KEY_PATH`
(config) ou `APP_STORE_CONNECT_API_KEY_PATH` (ambiente). Nesse caso, o kit não
monta o JSON a partir do `.p8`.

### `flutter-deploy release <android|ios>`

Fluxo completo em um passo: calcula a próxima versão, atualiza o
`pubspec.yaml`, builda e publica.

```bash
flutter-deploy release android
flutter-deploy release android --patch
flutter-deploy release ios --minor
flutter-deploy release ios --major --yes
```

| Flag                      | Descrição                                              |
| ------------------------- | ------------------------------------------------------ |
| `--patch`                 | Correção: `1.4.2` → `1.4.3`                            |
| `--minor`                 | Funcionalidade: `1.4.2` → `1.5.0`                      |
| `--major`                 | Mudança que quebra: `1.4.2` → `2.0.0`                  |
| `--build <n>`             | Define o build number (padrão: soma 1)                 |
| `--track <track>`         | Track do Google Play (só Android)                      |
| `--dry-run`               | Mostra a versão calculada sem alterar nada             |
| `--yes`, `-y`             | Não pede confirmação                                   |

O build number **sempre** sobe:

| Comando                  | De         | Para       |
| ------------------------ | ---------- | ---------- |
| `release android`        | `1.4.2+57` | `1.4.2+58` |
| `release android --patch`| `1.4.2+57` | `1.4.3+58` |
| `release android --minor`| `1.4.2+57` | `1.5.0+58` |
| `release android --major`| `1.4.2+57` | `2.0.0+58` |

Se nenhuma flag de versão for informada, o comando pergunta (patch/minor/major).
Se o **build** falhar, a versão do `pubspec.yaml` é restaurada. Se o **publish**
falhar, a versão é mantida (o build já foi feito).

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

# Bundle ID do iOS. Vazio = detectar do projeto Xcode.
IOS_BUNDLE_ID=""

# Flavor do Flutter (ex.: production). Vazio = sem flavor.
# Quando definido, o build usa --flavor <value> e o output muda para
# build/app/outputs/bundle/<flavor>Release/ e build/ios/ipa/<app>-<flavor>.ipa
FLAVOR=""

# Caminho para arquivo de defines do Dart (ex.: dart_define/secrets.json).
# Aplica --dart-define-from-file=<path> no build.
DART_DEFINE_FROM_FILE=""

# App Store Connect API key (TestFlight).
ASC_KEY_ID=""
ASC_ISSUER_ID=""
ASC_KEY_PATH=""
ASC_API_KEY_PATH=""
```

| Chave              | Padrão       | Descrição                                                    |
| ------------------ | ------------ | ------------------------------------------------------------ |
| `APP_DIR`          | `""`         | Caminho do app Flutter. Vazio faz a detecção automática.     |
| `OUTPUT_DIR`       | `"dist"`     | Onde os artefatos são gravados, relativo à raiz do projeto.  |
| `ANDROID_PACKAGE`  | `""`         | `applicationId` do app. Vazio detecta do `build.gradle`.     |
| `ANDROID_TRACK`    | `"internal"` | Track padrão de publicação no Google Play.                   |
| `PLAY_JSON_KEY`    | `""`         | Caminho do JSON da service account do Google Play.           |
| `IOS_BUNDLE_ID`          | `""`         | Bundle ID do iOS. Vazio detecta do `project.pbxproj`.        |
| `FLAVOR`                 | `""`         | Flavor do Flutter (ex.: `production`).                       |
| `DART_DEFINE_FROM_FILE`  | `""`         | Caminho do arquivo de defines (ex.: `dart_define/secrets.json`). |
| `ASC_KEY_ID`             | `""`         | Key ID da App Store Connect API key.                         |
| `ASC_ISSUER_ID`    | `""`         | Issuer ID da App Store Connect API key.                      |
| `ASC_KEY_PATH`     | `""`         | Caminho do arquivo `.p8`.                                    |
| `ASC_API_KEY_PATH` | `""`         | JSON pronto da API key (alternativa às três chaves acima).   |

O arquivo é lido por um parser restrito: **não é executado como shell**. Não
armazene segredos nele.

## Monorepos

O `build` procura apps em `apps/*` que tenham `pubspec.yaml` e o diretório da
plataforma (`android/` ou `ios/`).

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

Sem flavor (`FLAVOR=""`):

```text
<OUTPUT_DIR>/<app>/
├── android/
│   ├── apk/app-release.apk
│   └── aab/app-release.aab
└── ios/
    └── ipa/<app>.ipa
```

Com flavor (ex.: `FLAVOR="production"`):

```text
<OUTPUT_DIR>/<app>/
├── android/
│   ├── apk/app-production-release.apk
│   └── aab/app-release.aab
└── ios/
    └── ipa/<app>-production.ipa
```

Exemplo com os padrões:

```text
dist/meu_app/android/apk/app-release.apk
dist/meu_app/android/aab/app-release.aab
dist/meu_app/ios/ipa/Runner.ipa
```

## Fluxo local

O kit é para rodar **na sua máquina**, direto no terminal. Não precisa de CI,
servidor, pipeline nem subir este projeto pra lugar nenhum.

Fluxo do dia a dia:

```bash
# Android
flutter-deploy build android --aab
flutter-deploy publish android --track internal

# iOS
flutter-deploy build ios
flutter-deploy publish ios
```

O `build` gera o artefato em `dist/`, e o `publish` pega esse artefato e envia
pelo fastlane. Cada passo pede confirmação antes de publicar.

Ou tudo de uma vez, já subindo a versão:

```bash
flutter-deploy release android --patch
flutter-deploy release ios --minor
```

Credenciais ficam só na sua máquina:

- Google Play: service account JSON apontada por `PLAY_JSON_KEY` no
  `.flutter-deploy/config` (ou `PLAY_STORE_JSON_KEY` no ambiente).
- App Store Connect: `.p8` + IDs em `ASC_KEY_ID`, `ASC_ISSUER_ID` e
  `ASC_KEY_PATH` (ou um JSON pronto em `ASC_API_KEY_PATH`).

O `init` adiciona `.flutter-deploy/` e `dist/` ao `.gitignore` do seu projeto
(se ainda não estiverem lá). Os JSONs e chaves também ficam fora do controle de
versão.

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
lib/build.sh         # comandos build android/ios
lib/publish.sh       # comandos publish (fastlane supply/pilot)
lib/release.sh       # comando release (versão + build + publish)
scripts/lint.sh      # lint
```

## Limitações atuais

- iOS exige macOS, Xcode e assinatura configurada no projeto.
- A publicação iOS vai apenas para o TestFlight (App Store ainda não).
- Os artefatos usam o nome padrão do Flutter (`app-release.*`); versionamento
  no nome do arquivo ainda não é feito.
- O `publish` envia apenas o binário; metadados, screenshots e changelogs do
  fastlane não são gerenciados pelo kit.
