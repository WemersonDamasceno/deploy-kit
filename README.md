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
```

| Chave        | Padrão   | Descrição                                                        |
| ------------ | -------- | ---------------------------------------------------------------- |
| `APP_DIR`    | `""`     | Caminho do app Flutter. Vazio faz a detecção automática.         |
| `OUTPUT_DIR` | `"dist"` | Onde os artefatos são gravados, relativo à raiz do projeto.      |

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
scripts/lint.sh      # lint
```

## Limitações atuais

- Apenas Android. iOS está no roadmap.
- Ainda não há publicação em loja (Play Store / App Store).
- Os artefatos usam o nome padrão do Flutter (`app-release.*`); versionamento
  no nome do arquivo ainda não é feito.
