-- diag.lua: utilitarios de log e introspeccao (sem efeitos no jogo).
-- Uso: mod:dofile("scripts/diag.lua", "[TAG]", tabelaDestino)
local mod, TAG, D = ...

-- CORRECAO dos crashes 19:56 e 20:50: o log do jogo (GamCLuaManager::log) trata a mensagem
-- como formato printf; um '%' no texto ("+25% ...") derrubou o jogo. Nunca enviar '%' ao log.
local function semPercent(msg)
	return (tostring(msg):gsub("%%", " pct"))
end
function D.log(msg) mod:log(semPercent(TAG .. " " .. tostring(msg))) end
function D.warn(msg) mod:logWarning(semPercent(TAG .. " " .. tostring(msg))) end
function D.err(msg) mod:logError(semPercent(TAG .. " " .. tostring(msg))) end

local function chavesDe(t)
	local ks = {}
	for k in pairs(t) do ks[#ks + 1] = tostring(k) end
	table.sort(ks)
	return table.concat(ks, ", ")
end

-- Registra no log tudo que for possivel descobrir sobre um objeto.
function D.dump(rotulo, obj)
	local ok, e = pcall(function()
		D.log(rotulo .. ": type=" .. type(obj) .. " valor=" .. tostring(obj))
		if obj == nil then return end
		if type(obj) == "table" then D.log(rotulo .. " campos: " .. chavesDe(obj)) end
		local mt = getmetatable(obj)
		if mt == nil then D.log(rotulo .. " sem metatable"); return end
		if type(mt) ~= "table" then D.log(rotulo .. " metatable protegida: " .. tostring(mt)); return end
		D.log(rotulo .. " metatable: " .. chavesDe(mt))
		if type(mt.__index) == "table" then D.log(rotulo .. " __index: " .. chavesDe(mt.__index)) end
	end)
	if not ok then D.warn(rotulo .. " dump falhou: " .. tostring(e)) end
end

-- Executa fn protegida; registra OK/FALHA. Retorna ok, resultado.
function D.safe(rotulo, fn)
	local ok, res = pcall(fn)
	if ok then D.log("OK: " .. rotulo) else D.err("FALHA: " .. rotulo .. " -> " .. tostring(res)) end
	return ok, res
end
