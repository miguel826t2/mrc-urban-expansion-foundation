-- Densidade Urbana: le o valor VANILLA de cada asset (foundation.findAsset) e aplica o ajuste
-- com overrideAsset (API documentada). Se a leitura falhar, o asset NAO e alterado (fica no log).
-- Nao mexe em velocidade de producao, receitas, insumos, consumo, salarios nem manutencao.
local mod = foundation.createMod()
local D = {}
mod:dofile("scripts/diag.lua", "[DENSIDADE]", D)
D.log("Carregando. Versao do jogo = " .. tostring(foundation.getGameVersion()))

local resumo = {}
local function conta(grupo, campo)
	resumo[grupo] = resumo[grupo] or { ok = 0, pulados = 0 }
	resumo[grupo][campo] = resumo[grupo][campo] + 1
end

-- Le um campo numerico do asset vanilla. Devolve nil se nao conseguir.
local function ler(id, campo)
	local ok, v = pcall(function() return foundation.findAsset(id)[campo] end)
	if ok and type(v) == "number" then return v end
	return nil
end

-- O jogo valida o asset INTEIRO quando um mod o reescreve, e um unico override recusado derruba o mod
-- (visto no jogo: igreja sem RelatedJob.Job; pecas com construtor de portao sem ConstructorScalerConfig).
-- Esses assets vanilla incompletos sao detectados e deixados intocados.
local RECUSADOS_NO_JOGO = {   -- recusados pela validacao em 2026-11-20 (modding.log)
	BUILDING_FUNCTION_CHURCH = true,
	AGRI_BUILDING_PART_FESTIVE_CANOPY_ENTRANCE_DRAPES = true, AGRI_BUILDING_PART_FESTIVE_ENTRANCE_CURTAINS = true,
	AGRI_BUILDING_PART_FESTIVE_ENTRANCE_DRAPES = true, AGRI_BUILDING_PART_FESTIVE_FLOWER_ENTRANCE = true,
	AGRI_BUILDING_PART_FESTIVE_RIBBON_ENTRANCE = true, AGRI_BUILDING_PART_FESTIVE_TRIANGLE_ENTRANCE = true,
	BUILDING_PART_CASTLE_FORTIFICATION_STONE_CASTLE_GATEHOUSE = true
}

local function seguroParaOverride(id)
	if RECUSADOS_NO_JOGO[id] then return false, "recusado pela validacao do jogo" end
	local ok, asset = pcall(function() return foundation.findAsset(id) end)
	if not ok or asset == nil then return false, "asset nao encontrado" end
	local temJob, job = pcall(function() return asset.RelatedJob end)
	if temJob and job ~= nil then
		local okJ, j = pcall(function() return job.Job end)
		local okB, b = pcall(function() return job.Behavior end)
		if (okJ and j == nil) or (okB and b == nil) then return false, "RelatedJob incompleto no vanilla" end
	end
	local temC, constr = pcall(function() return asset.ConstructorData end)
	if temC and constr ~= nil then
		local okS, cfg = pcall(function() return constr.ConstructorScalerConfig end)
		if okS and cfg == nil and tostring(constr):upper():find("GATE", 1, true) then
			return false, "construtor de portao sem ConstructorScalerConfig no vanilla"
		end
	end
	return true
end
D.seguroParaOverride = seguroParaOverride

local function ajustar(grupo, id, campo, novoValor)
	local seguro, motivo = seguroParaOverride(id)
	if not seguro then
		D.warn(grupo .. ": " .. id .. " mantido vanilla (" .. motivo .. ")")
		conta(grupo, "pulados")
		return
	end
	local antes = ler(id, campo)
	if antes == nil then
		D.warn(grupo .. ": " .. id .. "." .. campo .. " nao legivel - asset mantido vanilla")
		conta(grupo, "pulados")
		return
	end
	local novo = novoValor(antes)
	local ok, e = pcall(function() mod:overrideAsset({ Id = id, [campo] = novo }) end)
	if ok then
		D.log(grupo .. ": " .. id .. "." .. campo .. " " .. antes .. " -> " .. novo)
		conta(grupo, "ok")
	else
		D.err(grupo .. ": " .. id .. " override falhou: " .. tostring(e))
		conta(grupo, "pulados")
	end
end

---------------------------------------------------------------------------
-- 1) Armazens e celeiros: capacidade por slot (SocketCapacity) x10 e numero de slots (SocketCount) x2
local ARMAZENS = { "BUILDING_FUNCTION_WAREHOUSE", "BUILDING_FUNCTION_GRANARY", "BUILDING_FUNCTION_MONASTERY_STORAGE",
	"BUILDING_FUNCTION_CITY_MARKET_STORAGE", "BUILDING_FUNCTION_CASTLE_ARMORY" }
D.safe("armazens", function()
	for _, id in ipairs(ARMAZENS) do
		ajustar("armazens", id, "SocketCapacity", function(v) return math.floor(v * 10 + 0.5) end)
		ajustar("slots", id, "SocketCount", function(v) return math.floor(v * 2 + 0.5) end)
	end
end)

-- Expansoes modulares: confere qual funcao cada peca usa. Se for uma das funcoes acima,
-- os slots extras dela tambem foram dobrados; senao, avisa (a funcao nao tem ID documentado).
D.safe("expansoes de armazem", function()
	local conhecidas = {}
	for _, id in ipairs(ARMAZENS) do
		pcall(function() conhecidas[tostring(foundation.findAsset(id))] = id end)
	end
	for _, parte in ipairs({ "BUILDING_PART_WAREHOUSE", "BUILDING_PART_WAREHOUSE_IMPROVEMENT_STORAGE",
		"BUILDING_PART_GRANARY", "BUILDING_PART_GRANARY_GRANARY_DEPOT" }) do
		local ok, f = pcall(function() return foundation.findAsset(parte).AssetBuildingFunction end)
		local nome = ok and f ~= nil and tostring(f) or "sem funcao"
		local slots = nil
		pcall(function() slots = f.SocketCount end)
		if conhecidas[nome] then
			D.log("expansoes: " .. parte .. " usa " .. conhecidas[nome] .. " - coberta (slots dobrados)")
		else
			D.warn("expansoes: " .. parte .. " usa '" .. nome .. "' (SocketCount=" .. tostring(slots)
				.. ") - NAO coberta: funcao sem ID documentado")
		end
	end
end)

-- 3) Moradias: OccupationCapacityMultiplier x2 (vale para todos os niveis de casa)
D.safe("moradias", function()
	ajustar("moradias", "BUILDING_FUNCTION_HOUSING", "OccupationCapacityMultiplier", function(v) return v * 2 end)
end)

-- 5) Barracas de mercado: capacidade de estoque x2
D.safe("barracas", function()
	for _, id in ipairs({ "BUILDING_FUNCTION_FOOD_MARKET", "BUILDING_FUNCTION_GOODS_MARKET", "BUILDING_FUNCTION_LUXURY_MARKET",
		"BUILDING_FUNCTION_CITY_MARKET_TABLE_FOOD", "BUILDING_FUNCTION_CITY_MARKET_TABLE_GOODS",
		"BUILDING_FUNCTION_CITY_MARKET_TABLE_LUXURY", "BUILDING_FUNCTION_CASTLE_MESS_HALL",
		"BUILDING_FUNCTION_MONASTERY_REFECTORY" }) do
		local override = false
		pcall(function() override = foundation.findAsset(id).IsOverrideCapacity == true end)
		if override then
			ajustar("barracas", id, "CapacityPerSlot", function(v) return math.floor(v * 2 + 0.5) end)
		else
			ajustar("barracas", id, "CapacityMultiplier", function(v) return math.floor(v * 2 + 0.5) end)
		end
	end
end)

-- 6) Servicos: capacidade de atendimento das igrejas (CapacityMultiplier) x4
D.safe("igrejas", function()
	for _, id in ipairs({ "BUILDING_FUNCTION_CHURCH", "BUILDING_FUNCTION_RUSTIC_CHURCH",
		"BUILDING_FUNCTION_MONASTERY_ABBATIAL", "BUILDING_FUNCTION_MONASTERY_CHAPEL" }) do
		ajustar("igrejas", id, "CapacityMultiplier", function(v) return v * 4 end)
	end
end)

-- 7) Locais de producao: WorkerCapacity +3 (pula os que calculam vagas por proporcao)
local PRODUCAO = {
	-- BUILDING_FUNCTION_WORKPLACE (producao; patrulha de guarda excluida)
	"AGRI_BUILDING_FUNCTION_CIDER_HOUSE", "AGRI_BUILDING_FUNCTION_DRYING_KILN", "BUILDING_FUNCTION_BAKERY",
	"BUILDING_FUNCTION_BLACKSMITH", "BUILDING_FUNCTION_BOWYERS_HUT", "BUILDING_FUNCTION_BREWERY", "BUILDING_FUNCTION_BUTCHER",
	"BUILDING_FUNCTION_CANDLE_WORKSHOP", "BUILDING_FUNCTION_CASTLE_PROVISIONER", "BUILDING_FUNCTION_CHEESE_MAKER",
	"BUILDING_FUNCTION_COAL_HUT", "BUILDING_FUNCTION_COMMON_WARES_WORKSHOP", "BUILDING_FUNCTION_COOPERAGE",
	"BUILDING_FUNCTION_GATHERING_HUT", "BUILDING_FUNCTION_GLASS_SMELTER", "BUILDING_FUNCTION_GOLD_SMELTER",
	"BUILDING_FUNCTION_HUNTERS_HUT", "BUILDING_FUNCTION_INN_BREWERY", "BUILDING_FUNCTION_IRON_MINE",
	"BUILDING_FUNCTION_IRON_SMELTER", "BUILDING_FUNCTION_JEWELER_WORKSHOP", "BUILDING_FUNCTION_MONASTERY_BEEKEEPING",
	"BUILDING_FUNCTION_MONASTERY_BERRY_GARDEN", "BUILDING_FUNCTION_MONASTERY_HERB_GARDEN", "BUILDING_FUNCTION_MONASTERY_KITCHEN",
	"BUILDING_FUNCTION_MONASTERY_SCRIPTORIUM", "BUILDING_FUNCTION_MONASTERY_WINERY", "BUILDING_FUNCTION_PAVIOR_YARD",
	"BUILDING_FUNCTION_SAWMILL", "BUILDING_FUNCTION_SPEARMAKERS_HUT", "BUILDING_FUNCTION_STONECUTTER_CAMP",
	"BUILDING_FUNCTION_STONEMASON_HUT", "BUILDING_FUNCTION_SWORDSMITH", "BUILDING_FUNCTION_TAILOR_WORKSHOP",
	"BUILDING_FUNCTION_WEAVER_HUT", "BUILDING_FUNCTION_WINDMILL", "BUILDING_FUNCTION_WOODCUTTER",
	-- fazendas, pesca, silvicultura, pedreiras, pecuaria, oficinas artesanais, cozinha, crofts (inclui DLC)
	"AGRI_BUILDING_FUNCTION_CABBAGE_FARM", "AGRI_BUILDING_FUNCTION_ORCHARD_APPLES", "AGRI_BUILDING_FUNCTION_ORCHARD_HAZELNUTS",
	"AGRI_BUILDING_FUNCTION_ORCHARD_PLUMS", "AGRI_BUILDING_FUNCTION_TURNIP_FARM", "AGRI_BUILDING_FUNCTION_TURNIP_GARDEN",
	"BUILDING_FUNCTION_HOP_FARM", "BUILDING_FUNCTION_MONASTERY_CABBAGE_GARDEN", "BUILDING_FUNCTION_VINEYARD",
	"BUILDING_FUNCTION_WHEAT_FARM", "BUILDING_FUNCTION_FISHING_HUT", "BUILDING_FUNCTION_FORESTER",
	"BUILDING_FUNCTION_QUARRY_GOLD", "BUILDING_FUNCTION_QUARRY_IRON", "BUILDING_FUNCTION_QUARRY_MARBLE",
	"BUILDING_FUNCTION_QUARRY_QUARTZ", "BUILDING_FUNCTION_QUARRY_STONE", "BUILDING_FUNCTION_DAIRY_FARM",
	"BUILDING_FUNCTION_SHEEP_FARM", "BUILDING_FUNCTION_SCULPTURE_WORKSHOP", "BUILDING_FUNCTION_STAINED_GLASS_WORKSHOP",
	"BUILDING_FUNCTION_TAVERN_KITCHEN", "AGRI_BUILDING_FUNCTION_COMMON_CROFT", "AGRI_BUILDING_FUNCTION_MONASTIC_CROFT"
}
D.safe("producao", function()
	for _, id in ipairs(PRODUCAO) do
		local ratio = ler(id, "WorkerRatioFromCapacity")
		local infinito = false
		pcall(function() infinito = foundation.findAsset(id).IsInfiniteCapacity == true end)
		if (ratio ~= nil and ratio > 0) or infinito then
			D.log("producao: " .. id .. " calcula vagas por proporcao/infinito - mantido vanilla")
			conta("producao", "pulados")
		else
			ajustar("producao", id, "WorkerCapacity", function(v) return math.floor(v + 3 + 0.5) end)
		end
	end
end)

-- 7b) Estoques dos locais de producao x3 (todos da lista PRODUCAO, inclusive os de vagas por proporcao):
--     InputInventoryCapacityMultiplier = estoque de insumos recebidos para producao
--     OutputCapacity                   = estoque de saida aguardando entrega
D.safe("estoques producao", function()
	for _, id in ipairs(PRODUCAO) do
		ajustar("estoque entrada", id, "InputInventoryCapacityMultiplier", function(v) return math.floor(v * 3 + 0.5) end)
		ajustar("estoque saida", id, "OutputCapacity", function(v) return math.floor(v * 3 + 0.5) end)
	end
end)

-- Logistica e servicos que acompanham a densidade: mais vagas (mesma regra de seguranca: pula
-- quem calcula vagas por proporcao ou tem capacidade infinita).
local VAGAS_EXTRAS = {
	{ grupo = "carregadores", extra = 3, ids = { "BUILDING_FUNCTION_WAREHOUSE", "BUILDING_FUNCTION_GRANARY",
		"BUILDING_FUNCTION_MONASTERY_STORAGE", "BUILDING_FUNCTION_CITY_MARKET_STORAGE", "BUILDING_FUNCTION_CASTLE_ARMORY" } },
	-- atendentes de mercado: removido a pedido (vagas extras faziam o mesmo vendedor atender varias barracas)
	{ grupo = "construtores", extra = 3, ids = { "BUILDING_FUNCTION_BUILDER_WORKSHOP" } },
	{ grupo = "coletores impostos", extra = 3, ids = { "BUILDING_FUNCTION_TAX_OFFICE" } }
}
D.safe("vagas de logistica e servicos", function()
	for _, g in ipairs(VAGAS_EXTRAS) do
		for _, id in ipairs(g.ids) do
			local ratio = ler(id, "WorkerRatioFromCapacity")
			local infinito = false
			pcall(function() infinito = foundation.findAsset(id).IsInfiniteCapacity == true end)
			if (ratio ~= nil and ratio > 0) or infinito then
				D.log(g.grupo .. ": " .. id .. " calcula vagas por proporcao/infinito - mantido vanilla")
				conta(g.grupo, "pulados")
			else
				ajustar(g.grupo, id, "WorkerCapacity", function(v) return math.floor(v + g.extra + 0.5) end)
			end
		end
	end
end)

-- 2) Impostos: arrecadacao x2 pelo modificador nativo TAXATION_CUMULATION_BONUS (+100 pct),
--    aplicado uma vez no inicio da partida. Faixas, felicidade e regras de taxacao intocadas.
D.safe("impostos", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_IMPOSTOS",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_IMPOSTOS" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_TAXATION_CUMULATION_BONUS", TaxationCumulationBonus = 1.0 }
			},
			-- Manutencao de territorio pela metade (modificador nativo, soma-se a dificuldade escolhida)
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_TERRITORIO" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_TERRITORY_UPKEEP", TerritoryUpkeepMultiplier = 0.5 }
			},
			-- Produtividade +60 pct: oficinas (ciclo 1/1.6 = 0.625) ...
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_PRODUCAO" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_PRODUCTION_CYCLE_DURATION_MULTIPLIER", ProductionCycleDurationMultiplier = 0.625 }
			},
			-- ... e fazendas/coleta (valor por coleta x1.6)
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_COLETA" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_FARM_RESOURCE_PRODUCTION", ResourceValuePerGatherMultiplier = 1.6 }
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_IMPOSTOS" } })
	conta("impostos", "ok")
	conta("manutencao territorio", "ok")
end)

-- Manutencao de territorio -90 pct: evento SEPARADO (id novo) para valer tambem em saves onde o
-- evento acima ja disparou. x0.2 sobre o x0.5 acima = x0.1 do valor do jogo (antes da normalizacao).
D.safe("manutencao territorio 90", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_TERRITORIO_90",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_TERRITORIO_90" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_TERRITORY_UPKEEP", TerritoryUpkeepMultiplier = 0.2 }
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_TERRITORIO_90" } })
	conta("manutencao territorio", "ok")
end)

-- NORMALIZACAO DO MODO DIFICIL (PRESET_CHALLENGE): compensa cada penalidade medida no log do jogo
-- (Desafio x Classico). Multiplicadores = 1 / penalidade. Somam-se aos bonus acima.
local UM_TERCO_A_MENOS = 1 / 1.5
local function regra(chave, modificador)
	return {
		DataType = "GAME_ACTION_APPLY_GAME_RULE",
		Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = chave },
		RuleModifier = modificador
	}
end
D.safe("normalizacao do modo dificil", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_NORMALIZACAO",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			-- FarmResourceProduction 0.67 -> x1.5
			regra("DENSIDADE_NORM_COLETA", { DataType = "GAME_RULE_MODIFIER_FARM_RESOURCE_PRODUCTION", ResourceValuePerGatherMultiplier = 1.5 }),
			-- ProductionCycleDuration 1.5 -> x0.667
			regra("DENSIDADE_NORM_CICLO", { DataType = "GAME_RULE_MODIFIER_PRODUCTION_CYCLE_DURATION_MULTIPLIER", ProductionCycleDurationMultiplier = UM_TERCO_A_MENOS }),
			-- TerritoryUpkeep 1.5 -> x0.667
			regra("DENSIDADE_NORM_TERRITORIO", { DataType = "GAME_RULE_MODIFIER_TERRITORY_UPKEEP", TerritoryUpkeepMultiplier = UM_TERCO_A_MENOS }),
			-- ResidentialMaxTaxRevenuePenalty 0.5 -> x2
			regra("DENSIDADE_NORM_IMPOSTO_RESIDENCIAL", { DataType = "GAME_RULE_MODIFIER_RESIDENTIAL_MAX_TAX_REVENUE", ResidentialMaxTaxRevenueMultiplier = 2.0 }),
			-- TradeScalingFactor 0.5 -> x2
			regra("DENSIDADE_NORM_COMERCIO", { DataType = "GAME_RULE_MODIFIER_TRADE_SCALING_FACTOR", TradeScalingFactorMultiplier = 2.0 }),
			-- ScaleEventInfluenceReward 0.5 -> x2 / ScaleEventResourceReward 0.5 -> x2
			regra("DENSIDADE_NORM_EVENTO_INFLUENCIA", { DataType = "GAME_RULE_MODIFIER_SCALE_EVENT_INFLUENCE_REWARD_AMOUNT", EventInfluenceRewardScalerMultiplier = 2.0 }),
			regra("DENSIDADE_NORM_EVENTO_RECURSOS", { DataType = "GAME_RULE_MODIFIER_SCALE_EVENT_RESOURCE_REWARD_AMOUNT", EventResourceRewardScalerMultiplier = 2.0 }),
			-- MilitaryMissionImpairmentChance 1.5 -> x0.667
			regra("DENSIDADE_NORM_MILITAR", { DataType = "GAME_RULE_MODIFIER_MILITARY_MISSSION_IMPAIRMENT_CHANCE", ImpairmentMultiplier = UM_TERCO_A_MENOS }),
			-- ResourceRegrowth 4.0 -> x0.25 (recursos naturais que se renovam + javalis + arvores)
			regra("DENSIDADE_NORM_REGENERACAO", { DataType = "GAME_RULE_MODIFIER_NATURAL_RESOURCES_REGROWTH_DURATION",
				AssetResourceList = { "BERRIES", "HERBS", "FISH", "BOAR" }, BoarResource = "BOAR",
				ReplenishDurationMultiplier = 0.25, IncludeTrees = true }),
			-- UnlimitedSmallMinerals False -> True
			regra("DENSIDADE_NORM_MINERAIS", { DataType = "GAME_RULE_MODIFIER_UNLIMITED_SMALL_MINERAL_DEPOSIT",
				AssetResourceList = { "STONE", "IRON_ORE", "GOLD_ORE", "MARBLE", "QUARTZ" } })
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_NORMALIZACAO" } })
	conta("normalizacao dificil", "ok")
end)

-- Comercio: limites mensais por nivel de rota x4 (regra vanilla TRADE_SETTINGS).
-- Precos (ScalingFactor), volume para evoluir rota e demais campos ficam vanilla.
D.safe("comercio", function()
	for _, campo in ipairs({ "SoldToTraderPerMonthFactorMultiplier", "BoughtFromTraderPerMonthFactorMultiplier" }) do
		ajustar("comercio", "TRADE_SETTINGS", campo, function(v) return math.floor(v * 4 + 0.5) end)
	end
end)

-- Producao x2 por ciclo (receita) em extracao/refino de madeira, ferro, ouro, marmore, pedra e carvao.
-- Dobra so o que a receita PRODUZ; o que ela consome fica igual. Soma-se ao +60 pct global.
local RECEITAS_X2 = {
	"WORKPLACE_RECIPE_WOODCUTTER_WOOD", "WORKPLACE_RECIPE_SAWMILL_PLANK",
	"WORKPLACE_RECIPE_IRON_MINE_IRON_ORE", "WORKPLACE_RECIPE_QUARRY_IRON", "WORKPLACE_RECIPE_IRON_SMELTER_IRON",
	"WORKPLACE_RECIPE_QUARRY_GOLD", "WORKPLACE_RECIPE_GOLD_SMELTER_GOLD_BARS",
	"WORKPLACE_RECIPE_QUARRY_MARBLE",
	"WORKPLACE_RECIPE_QUARRY_STONE", "WORKPLACE_RECIPE_STONECUTTER_CAMP_STONE", "WORKPLACE_RECIPE_STONEMASON_HUT_POLISHED_STONE",
	"WORKPLACE_RECIPE_COAL_HUT_COAL"
}
local IDS_RECURSO_RECEITA = { "WOOD", "PLANK", "IRON_ORE", "IRON", "GOLD_ORE", "GOLD_BARS", "MARBLE", "STONE",
	"POLISHED_STONE", "COAL" }
D.safe("receitas x2", function()
	local nomeParaId = {}
	for _, id in ipairs(IDS_RECURSO_RECEITA) do
		pcall(function() nomeParaId[tostring(foundation.findAsset(id))] = id end)
	end
	for _, rid in ipairs(RECEITAS_X2) do
		local ok, e = pcall(function()
			local col = foundation.findAsset(rid).ResourceListProduced.Collection
			local novo, txt = {}, {}
			for i = 1, #col do
				local res = nomeParaId[tostring(col[i].Resource)]
				if res == nil then error("recurso produzido nao identificado: " .. tostring(col[i].Resource)) end
				local q = col[i].Quantity or 0
				novo[#novo + 1] = { Resource = res, Quantity = q * 2 }
				txt[#txt + 1] = res .. " " .. q .. " -> " .. (q * 2)
			end
			if #novo == 0 then error("lista produzida vazia") end
			mod:overrideAsset({ Id = rid, ResourceListProduced = novo })
			D.log("receitas x2: " .. rid .. " " .. table.concat(txt, ", "))
		end)
		if ok then conta("receitas x2", "ok") else
			D.warn("receitas x2: " .. rid .. " mantida vanilla (" .. tostring(e) .. ")")
			conta("receitas x2", "pulados")
		end
	end
end)

-- Felicidade +30 pct permanente para todos: evento proprio (id novo, vale tambem em saves em andamento).
-- GAME_RULE_MODIFIER_HAPPINESS.BonusHappinessPercentage (documentado; padrao 0.1 = 10 pct).
D.safe("felicidade", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_FELICIDADE",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_FELICIDADE" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_HAPPINESS", BonusHappinessPercentage = 0.3 }
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_FELICIDADE" } })
	conta("felicidade", "ok")
end)

-- Vagas de decretos e privilegios +3 cada (vanilla: ate 3 decretos e ate 3 privilegios por estamento,
-- abertos por desbloqueaveis). Acoes nativas GAME_ACTION_UNLOCK_EDICT_SLOT / _PRIVILEGE_SLOT, permanentes.
D.safe("vagas decretos e privilegios", function()
	local acoes = { { DataType = "GAME_ACTION_UNLOCK_EDICT_SLOT", SlotCount = 3, IsPermanentSlotCount = true } }
	for _, estamento in ipairs({ "CLERGY", "KINGDOM", "LABOUR" }) do
		acoes[#acoes + 1] = { DataType = "GAME_ACTION_UNLOCK_PRIVILEGE_SLOT", AssetEstate = estamento,
			SlotCount = 3, IsPermanentSlotCount = true }
	end
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_VAGAS_DECRETOS",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = acoes
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_VAGAS_DECRETOS" } })
	conta("vagas decretos e privilegios", "ok")
end)

-- Experiencia x3 (bonus +200 pct) para trabalhadores (JOB_LEARNING_SPEED) e soldados (MILITARY_TRAINING).
-- Evento proprio, permanente, vale tambem em saves em andamento.
D.safe("experiencia", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_EXPERIENCIA",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_XP_TRABALHO" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_JOB_LEARNING_SPEED", XPBonusPercentage = 2.0 }
			},
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_XP_MILITAR" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_MILITARY_TRAINING", XPBonusPercentage = 2.0 }
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_EXPERIENCIA" } })
	conta("experiencia", "ok")
end)

-- Imigracao: ondas com metade do intervalo (ImmigrationWaveDelayInDays / 2, arredondado para baixo, minimo 1).
-- Vanilla documentado 7 dias -> 3 (ritmo ~2.3x; 4 dias daria so 1.75x).
D.safe("imigracao", function()
	ajustar("imigracao", "DEFAULT_IMMIGRATION_SETTINGS", "ImmigrationWaveDelayInDays",
		function(v) return math.max(1, math.floor(v / 2)) end)
end)

-- Companhias militares x3 soldados (5 -> 15): cada acampamento e um BUILDING_FUNCTION_ENCAMPMENT
-- (workplace); as vagas (WorkerCapacity) sao os soldados da companhia.
D.safe("companhias", function()
	for _, id in ipairs({ "BUILDING_FUNCTION_CASTLE_ENCAMPMENT_KEEP", "BUILDING_FUNCTION_CASTLE_ENCAMPMENT_SWORD",
		"BUILDING_FUNCTION_CASTLE_ENCAMPMENT_SPEAR", "BUILDING_FUNCTION_CASTLE_ENCAMPMENT_BOW" }) do
		local ratio = ler(id, "WorkerRatioFromCapacity")
		if ratio ~= nil and ratio > 0 then
			D.log("companhias: " .. id .. " calcula vagas por proporcao - mantido vanilla")
			conta("companhias", "pulados")
		else
			ajustar("companhias", id, "WorkerCapacity", function(v) return v * 3 end)
		end
	end
end)

-- Arvores crescem 3x mais rapido: so arvores (lista de recursos vazia + IncludeTrees), duracao x1/3.
-- Soma-se a normalizacao do Desafio (x0.25). Evento proprio, vale em saves em andamento.
D.safe("arvores", function()
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_ARVORES",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_APPLY_GAME_RULE",
				Descriptor = { DataType = "GAME_RULE_MODIFIER_DESCRIPTOR_STRING", StringValue = "DENSIDADE_REGRA_ARVORES" },
				RuleModifier = { DataType = "GAME_RULE_MODIFIER_NATURAL_RESOURCES_REGROWTH_DURATION",
					AssetResourceList = {}, BoarResource = "BOAR", ReplenishDurationMultiplier = 1 / 3, IncludeTrees = true }
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_ARVORES" } })
	conta("arvores", "ok")
end)

-- Inicio rico: 5000 moedas + 500 de madeira, tabua, pedra, pedra polida e ferramentas, uma unica vez por
-- partida (evento nao recorrente, GAME_ACTION_GIVE_RESOURCE_LIST). Para as 5000 moedas caberem,
-- a capacidade inicial de ouro (DEFAULT_BALANCING.InitialGoldCapacity, vanilla 500) sobe para no minimo 5000.
D.safe("inicio rico", function()
	ajustar("inicio rico", "DEFAULT_BALANCING", "InitialGoldCapacity", function(v) return math.max(v, 5000) end)
	mod:registerAsset({
		DataType = "EVENT",
		Id = "DENSIDADE_EVENTO_INICIO_RICO",
		Title = "DENSIDADE_EVENTO_TITULO",
		Description = "DENSIDADE_EVENTO_DESC",
		DaysToFirst = 0,
		IsRecurrent = false,
		ConditionList = { { DataType = "GAME_CONDITION_POPULATION_COUNT", PopulationCount = 0 } },
		ActionList = {
			{
				DataType = "GAME_ACTION_GIVE_RESOURCE_LIST",
				ResourceCollection = {
					{ Resource = "GOLD_COINS", Quantity = 5000 },
					{ Resource = "WOOD", Quantity = 500 },
					{ Resource = "PLANK", Quantity = 500 },
					{ Resource = "STONE", Quantity = 500 },
					{ Resource = "POLISHED_STONE", Quantity = 500 },
					{ Resource = "TOOL", Quantity = 500 }
				}
			}
		}
	})
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", EventListGlobal = { Action = "APPEND", "DENSIDADE_EVENTO_INICIO_RICO" } })
end)

-- Erario (tesouro): capacidade de moedas x3. CapacityMultiplier escala com o tamanho do modulo,
-- entao o tamanho minimo tambem fica x3.
D.safe("erario", function()
	ajustar("erario", "BUILDING_FUNCTION_TREASURY", "CapacityMultiplier", function(v) return math.floor(v * 3 + 0.5) end)
end)

-- Compra de territorio -90 pct: le o preco vanilla (DEFAULT_BALANCING.TerritoryRegionPrice)
-- e grava cada recurso com 10 pct da quantidade (minimo 1).
local IDS_PRECO = { "GOLD_COINS", "WOOD", "STONE", "PLANK", "TOOL", "BERRIES", "FISH", "BREAD", "IRON", "POLISHED_STONE",
	"MARBLE", "GLASS", "CLOTHES", "COMMON_WARES", "WHEAT", "FLOUR", "BEER", "MEAT", "CHEESE", "SPEAR", "SWORD" }
D.safe("compra de territorio", function()
	local nomeParaId = {}
	for _, id in ipairs(IDS_PRECO) do
		pcall(function() nomeParaId[tostring(foundation.findAsset(id))] = id end)
	end
	local col = foundation.findAsset("DEFAULT_BALANCING").TerritoryRegionPrice.Collection
	local novo, txt = {}, {}
	for i = 1, #col do
		local id = nomeParaId[tostring(col[i].Resource)]
		if id == nil then error("recurso do preco nao identificado: " .. tostring(col[i].Resource)) end
		local q = col[i].Quantity or 0
		local reduzido = (q > 0) and math.max(1, math.floor(q * 0.1 + 0.5)) or 0
		novo[#novo + 1] = { Resource = id, Quantity = reduzido }
		txt[#txt + 1] = id .. " " .. q .. " -> " .. reduzido
	end
	if #novo == 0 then error("preco vanilla vazio ou ilegivel") end
	mod:overrideAsset({ Id = "DEFAULT_BALANCING", TerritoryRegionPrice = novo })
	D.log("territorio: preco de compra " .. table.concat(txt, ", "))
	conta("compra territorio", "ok")
end)

-- Embelezamento x2 e raio decorativo x2; raio de barulho/sujeira x0.1 (todas as pecas)
D.safe("decoracao e desejabilidade", function()
	mod:dofile("scripts/partes.lua", D)
	mod:dofile("scripts/decoracao.lua", D, ler, conta)
end)

local p = {}
for g, r in pairs(resumo) do p[#p + 1] = g .. " " .. r.ok .. " ok/" .. r.pulados .. " mantidos" end
table.sort(p)
D.log("RESUMO: " .. table.concat(p, " | "))
D.log("Carregamento terminado")
