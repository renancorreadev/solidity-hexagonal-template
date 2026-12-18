# solidity-hexagonal-template

Ponto de partida para projetos de smart contracts em Solidity com **arquitetura hexagonal** e **segurança desde o
primeiro commit**. Para começar um projeto, use o botão **Use this template** no GitHub. O projeto já nasce com:

- um contrato de exemplo completo (um cofre com papéis, pausa, limite e ciclo de vida), organizado em camadas;
- testes em todas as camadas: unidade do domínio, integração, invariantes, Echidna, Medusa, Halmos e Certora;
- CI com qualidade (Foundry) e segurança pela
  [solidity-security-toolbox](https://github.com/renancorreadev/solidity-security-toolbox), com relatório HTML.

| Peça | Versão |
| --- | --- |
| Solidity | 0.8.39 (`evm_version = "osaka"`: ajuste para a rede-alvo) |
| OpenZeppelin Contracts e Contracts Upgradeable | v5.7.0 |
| forge-std | v1.17.0 |
| Foundry | v1.10.1 |

## Arquitetura

```
src/
├── Vault.sol                              adaptador: o contrato implantado
├── core/VaultLogic.sol                    domínio: regras de negócio puras
├── interfaces/
│   ├── inbound/IVault.sol                 porta de entrada: a API do contrato
│   └── outbound/IComplianceRegistry.sol   porta de saída: o que o domínio precisa de fora
├── types/Vault.sol, Roles.sol             enums, structs e ids dos papéis
├── errors/Common.sol, Vault.sol           erros de nível de arquivo
└── events/Vault.sol                       eventos de nível de arquivo
```

| Camada | Pode | Não pode |
| --- | --- | --- |
| `core/` | regras de negócio em bibliotecas `internal pure`/`view` sobre valores simples; reverter com os erros do domínio | ler storage, chamar contrato externo, usar `msg.sender` ou `block.*` |
| adaptador (`src/<Contrato>.sol`) | storage ERC-7201, controle de acesso (AccessManager), pausa, reentrância, chamadas externas, eventos | decidir regra de negócio: ele pergunta ao `core/` |
| `interfaces/inbound/` | a API externa (o que usuários, operadores e serviços chamam) | depender de implementação |
| `interfaces/outbound/` | o que o domínio precisa de fora (registro, token, oráculo), na forma mínima | expor detalhes de quem implementa |
| `types/`, `errors/`, `events/` | o vocabulário do domínio, um arquivo por domínio, declarado no nível do arquivo e importado por nome | lógica |

**Regra de dependência:** o `core/` só importa `types/` e `errors/`. O adaptador importa todas as camadas.
Nada importa o adaptador.

**Por que assim:**
- a regra de negócio, que é o que mais muda e o que mais precisa de prova, fica num lugar só, puro e testável sem
  proxy, token nem papéis;
- o Halmos prova o `core/` para **todas** as entradas em segundos;
- a Certora prova o adaptador sem precisar modelar regra de negócio;
- trocar uma dependência externa (outro registro de KYC, outro token) é trocar o adaptador de saída, sem tocar no
  domínio.

### Convenções

- **Erros** do domínio com o prefixo `<Domínio>__` (`Vault__DepositAboveLimit`): declarados no nível do arquivo,
  dois domínios nunca colidem. Os comuns (`InvalidAccount`, `ZeroAmount`) ficam em `errors/Common.sol`.
- **Eventos** com nome simples (`Deposited`), porque são a API que os serviços off-chain leem.
- Erros e eventos usados entram no ABI do contrato; os wrappers (TypeScript, Java) continuam completos.
- **Storage** em ERC-7201 (`template.storage.<Contrato>`); calcule o slot com
  `cast index-erc7201 <namespace>`.
- **Upgrade** UUPS autorizado pelo AccessManager (`ADMIN_ROLE`, de preferência um timelock). Funções de operação
  ligadas a papéis pelo deploy (`types/Roles.sol`).
- **Comentários, NatSpec e mensagens** em inglês; documentação do projeto em português.

## Testes e segurança

| Camada | Onde | Ferramenta | O que prova |
| --- | --- | --- | --- |
| domínio | `test/unit/core/` | Foundry (unidade + fuzz) | cada regra, caminho feliz e cada erro |
| domínio | `test/symbolic/` | Halmos | as regras para todas as entradas |
| adaptador | `test/integration/` | Foundry | storage, papéis, pausa, token, compliance, upgrade |
| sistema | `test/invariant/` | Foundry (handler) | soma dos saldos, solvência, ciclo de vida, saque nunca bloqueado, fechado = vazio |
| sistema | `test/echidna/` | Echidna | as mesmas invariantes, pelo adaptador do handler |
| sistema | `test/medusa/` + `medusa.json` | Medusa | as mesmas invariantes, como `property_*` |
| adaptador | `certora/` | Certora Prover (local) | crédito e débito exatos, isolamento de saldos, ciclo de vida, fechado = vazio |
| código | `slither.config.json`, `wake.toml` | Slither, Wake | padrões de vulnerabilidade |

O `security.toml` diz o que cada ferramenta roda nos perfis `pr` e `release`. O relatório HTML junta tudo, e as
regras da Certora aparecem traduzidas (`security/report/certora-rules.pt.toml`).

```sh
make check        # fmt, lint, build e testes, como o CI
make sec          # as 7 ferramentas de segurança na imagem da toolbox (perfil pr)
make report       # .sec/report.html
make sec-shell    # shell na imagem, com todas as ferramentas
```

## CI

| Workflow | Quando | O que faz |
| --- | --- | --- |
| `ci.yml` | todo PR e push na `main` | título Conventional Commits, qualidade (Foundry) e segurança (perfil `pr`, um job por ferramenta e o relatório) |
| `security-release.yml` | tag `v*` e manual | segurança no perfil `release` (campanhas longas, todas as provas) |

O workflow da toolbox fica fixado por commit e a imagem por digest. Atualizar as ferramentas é um PR que troca os
dois. Os checks para tornar obrigatórios na `main` são `titulo do PR`, `foundry (...)` e
`seguranca / <ferramenta>`.

## Trabalho com agentes

O [`CLAUDE.md`](CLAUDE.md) traz a arquitetura, o fluxo de uma entrega (issue, design, código, testes e PR), quando
parar e perguntar, e a definição de pronto. Os modelos de issue e de PR em `.github/` pedem o que o fluxo precisa.

## Começando um projeto a partir do template

1. **Use this template** e clone com `--recurse-submodules`.
2. Confira a toolchain: o solc na lista de bugs do Solidity e o `evm_version` igual ao da rede-alvo.
3. Troque o namespace de storage `template.storage.*` pelo do projeto e recalcule os slots.
4. Substitua o exemplo `Vault` pelos seus domínios, mantendo as camadas: `core/`, `interfaces/{inbound,outbound}/`,
   `types/`, `errors/` e `events/`.
5. Ajuste o `security.toml`:
   - `[report]`: título, projeto e tema;
   - `pr_rules` da Certora;
   - campanhas de cada perfil.
6. Primeiro PR com o CI verde; então proteja a `main` com os checks acima.
