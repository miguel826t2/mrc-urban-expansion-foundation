# MRC Urban Expansion

Mod de **Foundation** para construir cidades mais compactas. A versão **1.0.0** aumenta a capacidade da infraestrutura e acelera o crescimento, com ajustes sobre os dados já oferecidos pela API do jogo.

| Área | Exemplos |
|---|---|
| Construção e serviços | Moradias ×2, igrejas ×4 e +3 vagas em locais de produção compatíveis |
| Armazenamento | Slots de armazéns ×2 e capacidade por slot ×10 |
| Economia | Arrecadação ×2, produção global +60%, limites de comércio ×4 e território mais barato |
| Crescimento | Experiência ×3, imigração ×2 e estoque inicial ampliado |

## Instalação e desenvolvimento

O mod usa Lua, JSON e o sistema nativo de mods de Foundation. Não requer compilação. Copie a pasta do mod, com `mod.json`, `mod.lua`, `scripts/` e `localization/`, para a pasta local `mods/` do jogo. Ative **Densidade Urbana**, nome registrado no manifesto, de preferência em uma partida nova.

Nesta etapa a validação foi estática. Alguns ajustes ocorrem no início da partida. Há campos que dependem de dados vanilla presentes e tipos de edifícios que são pulados pelo diagnóstico. A compatibilidade com outros mods que alteram os mesmos objetos precisa ser conferida.

- [Arquitetura, balanceamento e roteiro de validação](docs/DEVELOPMENT.md)
