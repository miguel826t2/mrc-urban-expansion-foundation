# Desenvolvimento

`mod.lua` lê valores com `foundation.findAsset` e aplica alterações localizadas via `overrideAsset`. Os scripts tratam decoração, peças e diagnóstico. As traduções em inglês e português são arquivos JSON. A API valida o asset completo; o projeto pula objetos incompletos ou com proporções especiais e registra o caso.

Os principais valores estão agrupados por tema no ponto de entrada. O manifesto registra o escopo atual. Alguns efeitos globais usam eventos de início e podem exigir partida nova. A prioridade de teste em jogo é comparar estoque, vagas, serviços, comércio e custo do território numa partida de teste, conferir os avisos de assets pulados e verificar conflitos com mods que fazem os mesmos overrides.

O laboratório de UI, consumo e integração externa fica separado no workspace. Esses experimentos estão fora da arquitetura e da instalação do MRC Urban Expansion.
