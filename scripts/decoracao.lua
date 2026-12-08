-- Embelezamento e desejabilidade residencial das pecas (BUILDING_PART), lidas do vanilla.
--  * Pecas decorativas (BeautificationValue > 0 ou categoria DECORATION):
--      BeautificationValue x2 e raio dos efeitos POSITIVOS em DESIRABILITY_RESIDENTIAL x2.
--  * Efeitos NEGATIVOS em DESIRABILITY_RESIDENTIAL (barulho/sujeira) de qualquer peca: raio x0.1.
--  * DesirabilityModifiers e uma LISTA: o override troca a lista inteira. Se qualquer item da peca
--    nao puder ser lido/mapeado por completo, a lista dessa peca fica VANILLA (so o log registra).
local mod, D, ler, conta = ...

local CAMADA_ALVO = "DESIRABILITY_RESIDENTIAL"
local CAMADAS = { "DESIRABILITY_FERTILITY", "DESIRABILITY_IRON_ORE", "DESIRABILITY_RESIDENTIAL" }
local TIPOS = { "ADD", "SUBTRACT", "MULTIPLY_POSITIVE", "MULTIPLY_NEGATIVE", "NULLIFY" } -- ordem do enum

local camadaPorNome = {}
for _, id in ipairs(CAMADAS) do
	pcall(function() camadaPorNome[tostring(foundation.findAsset(id))] = id end)
end

-- Converte o valor do enum lido em nome ("SUBTRACT"); nil se nao reconhecer.
local function nomeTipo(v)
	local s = tostring(v)
	local n = tonumber(s)
	if n then return TIPOS[n + 1] end
	local melhor = nil
	for _, nome in ipairs(TIPOS) do
		if s:find(nome, 1, true) and (melhor == nil or #nome > #melhor) then melhor = nome end
	end
	return melhor
end

local function negativo(tipo, valor)
	return tipo == "SUBTRACT" or tipo == "MULTIPLY_NEGATIVE" or (tipo == "ADD" and valor < 0)
end
local function positivo(tipo, valor)
	return tipo == "MULTIPLY_POSITIVE" or (tipo == "ADD" and valor > 0)
end

local listasAlteradas, listasMantidas, embelezadas = 0, 0, 0

for _, parte in ipairs(D.PARTES) do
	local okA, asset = pcall(function() return foundation.findAsset(parte) end)
	local seguro, motivo = D.seguroParaOverride(parte)
	if okA and asset ~= nil and not seguro then
		D.warn("decoracao: " .. parte .. " mantida vanilla (" .. tostring(motivo) .. ")")
	end
	if okA and asset ~= nil and seguro then
		local beleza = ler(parte, "BeautificationValue") or 0
		local decorativa = beleza > 0
		pcall(function() if tostring(asset.Category):find("DECORATION", 1, true) then decorativa = true end end)

		-- 1) peso de embelezamento x2
		if beleza > 0 then
			local ok = pcall(function() mod:overrideAsset({ Id = parte, BeautificationValue = beleza * 2 }) end)
			if ok then embelezadas = embelezadas + 1 end
		end

		-- 2) lista de efeitos de desejabilidade
		local okL, lista = pcall(function() return asset.DesirabilityModifiers end)
		local n = 0
		if okL and lista ~= nil then pcall(function() n = #lista end) end
		if n > 0 then
			local nova, mudou, completo, detalhes = {}, false, true, {}
			for i = 1, n do
				local okI, item = pcall(function()
					local it = lista[i]
					return { camada = camadaPorNome[tostring(it.Desirability)], tipo = nomeTipo(it.Type),
						raio = it.Radius, valor = it.Value }
				end)
				if not okI or item.camada == nil or item.tipo == nil or type(item.raio) ~= "number" or type(item.valor) ~= "number" then
					completo = false
					break
				end
				local raio = item.raio
				if item.camada == CAMADA_ALVO then
					if negativo(item.tipo, item.valor) then
						raio = item.raio * 0.1
					elseif decorativa and positivo(item.tipo, item.valor) then
						raio = item.raio * 2
					end
				end
				if raio ~= item.raio then
					mudou = true
					detalhes[#detalhes + 1] = item.tipo .. " " .. item.valor .. " raio " .. item.raio .. "->" .. raio
				end
				nova[#nova + 1] = { Desirability = item.camada, Type = item.tipo, Radius = raio, Value = item.valor }
			end
			if not completo then
				listasMantidas = listasMantidas + 1
				D.warn("decoracao: " .. parte .. " lista de desejabilidade ilegivel - mantida vanilla")
			elseif mudou then
				local ok, e = pcall(function() mod:overrideAsset({ Id = parte, DesirabilityModifiers = nova }) end)
				if ok then
					listasAlteradas = listasAlteradas + 1
					D.log("decoracao: " .. parte .. " " .. table.concat(detalhes, "; "))
				else
					listasMantidas = listasMantidas + 1
					D.err("decoracao: " .. parte .. " override falhou: " .. tostring(e))
				end
			end
		end
	end
end

D.log("decoracao: " .. embelezadas .. " pecas com embelezamento x2, " .. listasAlteradas
	.. " listas de desejabilidade ajustadas, " .. listasMantidas .. " mantidas vanilla por seguranca")
conta("embelezamento", "ok")
