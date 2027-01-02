# Thried iOS

Aplicativo de mensagens para iPhone e iPad, desenvolvido em SwiftUI nativo, com componentes Rust. Versão **0.1.22**, build **23**.

## Estrutura
- `Pixel/`: interface, recursos e persistência local.
- `core-rust/` e `Bridge/`: biblioteca Rust e integração Swift/C.
- `Artwork/` e `design/`: recursos e vetores de interface.
- `scripts/` e `tests/`: compilação e testes.
- `project.yml`: configuração do XcodeGen.
- `.eas/workflows/`: workflow de compilação iOS.
- `Licenses/`: avisos de licenças de dependências e dados.

## Compilar
Requisitos: macOS, Xcode com SDK iOS 26 ou superior, XcodeGen e Rust. O aplicativo tem implantação mínima iOS 17.

```sh
xcodegen generate
./scripts/build-unsigned-ipa.sh
```

O IPA gerado não possui assinatura. A instalação em dispositivo exige assinatura e provisionamento compatíveis. O bundle identifier é `com.pixel.messenger.ios`.

## Limitações
A versão atual usa dados locais e recursos demonstrativos, incluindo o Marketplace. Os anúncios, fotos e DMs ficam neste dispositivo até a integração de um servidor. Não há entrega real de mensagens, servidor conectado, pagamentos reais, backup na nuvem nem criptografia ponta a ponta.

## Versão
Consulte [CHANGELOG-0.1.22.md](CHANGELOG-0.1.22.md) para as mudanças da versão.

O histórico é versionado com commits e tags Git (por exemplo, `v0.1.17`, `v0.1.18`, `v0.1.19` `v0.1.20` `v0.1.21` e `v0.1.22`). Cada tag representa o código da respectiva compilação.

Credenciais, dados pessoais, arquivos compilados e capturas de tela de teste não fazem parte do repositório.
