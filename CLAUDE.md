# CLAUDE.md

Regras para agentes e pessoas que trabalham neste repositório.

## Arquitetura (obrigatória)

- Regra de negócio só em `src/core/`: bibliotecas `internal pure`/`view` sobre valores simples, sem storage, sem
  chamada externa, sem `msg.sender` e sem `block.*`.
- O contrato implantado (`src/<Contrato>.sol`) é o adaptador:
  1. lê o storage (ERC-7201);
  2. pergunta ao `core/`;
  3. grava o resultado;
  4. emite o evento;
  5. fala com o exterior.

  Ele nunca decide regra.
- Portas em `src/interfaces/inbound/` (API externa) e `src/interfaces/outbound/` (dependências externas, mínimas).
- Vocabulário em `src/types/`, `src/errors/` e `src/events/`: um arquivo por domínio, declarações de nível de arquivo,
  importadas por nome. Erros do domínio com o prefixo `<Domínio>__`; comuns em `errors/Common.sol`.
- O `core/` só importa `types/` e `errors/`.

## Código

- Solidity 0.8.39, `pragma` fixo, imports nomeados, OpenZeppelin v5.7.0 antes de código próprio.
- Upgrade UUPS autorizado pelo AccessManager; funções de operação com `restricted`, ligadas a papéis de
  `types/Roles.sol`.
- Checks-effects-interactions, `nonReentrant` com chamada externa e estado em jogo, `SafeERC20`.
- NatSpec, comentários, mensagens de `assert` e comentários de configuração em **inglês correto**; documentação em
  português.

## Testes: toda mudança sai com eles

| Mudou | Teste junto |
| --- | --- |
| regra no `core/` | `test/unit/core/` (caso feliz, cada erro, fuzz) e, se for crítica, um `check_` em `test/symbolic/` |
| adaptador | `test/integration/` (papéis, pausa, eventos, chamadas externas) |
| propriedade do sistema | invariante em `test/invariant/` + a ação no adaptador do Echidna e no harness do Medusa |
| garantia formal | regra em `certora/specs/`, com comentário `///` (inglês) e texto em `security/report/certora-rules.pt.toml` |

## Fluxo de uma entrega

1. **Issue.** É a fonte da verdade: regras, erros esperados e critérios de aceite. Se uma regra estiver ambígua,
   pergunte na issue antes de codar; não invente comportamento.
2. **Design.** Antes do código, comente na issue: funções, quem pode chamar, erros, eventos, invariantes e o que fica
   no `core/` e no adaptador.
3. **Branch** curta a partir da `main`: `feat/<tema>`, `fix/<tema>`, `docs/<tema>`, `ci/<tema>` ou `chore/<tema>`.
4. **Código e testes** juntos, na menor mudança que atende a issue, seguindo a tabela de testes acima.
5. **Verificação:** rode a definição de pronto e guarde a saída. Nada "passou" sem ter sido rodado.
6. **PR** com título em Conventional Commits (`tipo(escopo): descrição`), o modelo preenchido e `Closes #n`.
7. **CI verde** e então squash na `main`. Check vermelho se corrige na causa: não desligue ferramenta, não baixe limite
   e não suprima achado só para passar.

Pare e peça uma decisão antes de: mudar papéis ou upgrade, adicionar dependência, alterar o layout de storage, mexer
em `.github/` ou `security.toml`, e fazer qualquer deploy com broadcast.

## Definição de pronto

- `make check` passa (fmt, lint, build, testes).
- `make sec` sem falha (ou o CI verde): Slither, Wake, Foundry, Echidna, Medusa, Halmos e Certora.
- Cada supressão de lint, Slither ou Wake tem o motivo escrito na linha.
- Nada de chave, RPC ou segredo no Git; deploy só simulado ou em rede de laboratório.
