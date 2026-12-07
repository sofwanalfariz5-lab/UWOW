--[[
    Sambung Kata Helper & Auto-Type (Open Source - Free)
    Repository : https://github.com/sofwanalfariz/sambung-kata
    UI Library : WindUI (https://github.com/Footagesus/WindUI)
    License    : MIT
]]

-- Cleanup instance lama jika script dijalankan ulang (anti-dobel UI & loop)
if type(_G._SambungKataCleanup) == "function" then
	pcall(_G._SambungKataCleanup)
	task.wait(0.15)
end

-- Safe service references (kompatibel lintas executor PC & Mobile)
local cloneref = cloneref or clonereference or function(obj)
	return obj
end

local Players = cloneref(game:GetService("Players"))
local VirtualInputManager = cloneref(game:GetService("VirtualInputManager"))
local UserInputService = cloneref(game:GetService("UserInputService"))

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Konfigurasi Repository & Sumber Kamus
local REPO_OWNER = "sofwanalfariz"
local REPO_NAME = "sambung-kata"
local REPO_BRANCH = "main"
local REPO_URL = "https://github.com/" .. REPO_OWNER .. "/" .. REPO_NAME
local RAW_BASE = "https://raw.githubusercontent.com/" .. REPO_OWNER .. "/" .. REPO_NAME .. "/" .. REPO_BRANCH
local SCRIPT_VERSION = "2.0.0"
local CACHE_VERSION = "v2"
local CACHE_FOLDER = "SambungKata_Cache"

local WINDUI_URLS = {
	"https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
	"https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
}

local DICTIONARY_SOURCES = {
	{
		name = "KBBI Utama (Tier 1)",
		url = RAW_BASE .. "/kbbi/kbbi_core.txt",
		cacheFile = CACHE_FOLDER .. "/kbbi_core_" .. CACHE_VERSION .. ".txt",
		tier = 1,
	},
	{
		name = "KBBI Tambahan (Tier 2)",
		url = RAW_BASE .. "/kbbi/kbbi_extra.txt",
		cacheFile = CACHE_FOLDER .. "/kbbi_extra_" .. CACHE_VERSION .. ".txt",
		tier = 2,
	},
}

-- Safe HTTP GET lintas executor (HttpGet / request / http_request / syn.request)
local function safeHttpGet(url)
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and #body > 0 then
		return true, body
	end

	local reqFn = request or http_request or (syn and syn.request) or (http and http.request)
	if type(reqFn) == "function" then
		local reqOk, res = pcall(reqFn, {
			Url = url,
			Method = "GET",
		})
		if reqOk and type(res) == "table" and type(res.Body) == "string" and #res.Body > 0 then
			local status = res.StatusCode or 200
			if status >= 200 and status < 300 then
				return true, res.Body
			end
		end
	end

	return false, tostring(body or "HTTP request gagal")
end

-- Safe local cache helpers (opsional, tidak error jika executor tidak punya filesystem API)
local function readCache(path)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return nil
	end
	local ok, exists = pcall(isfile, path)
	if not ok or not exists then
		return nil
	end
	local readOk, content = pcall(readfile, path)
	if readOk and type(content) == "string" and #content > 100 then
		return content
	end
	return nil
end

local function writeCache(path, content)
	if type(writefile) ~= "function" then
		return
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			if not isfolder(CACHE_FOLDER) then
				makefolder(CACHE_FOLDER)
			end
		end
		writefile(path, content)
	end)
end

-- Load WindUI Open-Source Library (dengan fallback URL)
local WindUI = nil
do
	local lastErr = "Unknown error"
	for _, url in ipairs(WINDUI_URLS) do
		local ok, body = safeHttpGet(url)
		if ok then
			local loadOk, lib = pcall(function()
				local fn, compileErr = loadstring(body)
				if not fn then
					error(compileErr or "loadstring gagal")
				end
				return fn()
			end)
			if loadOk and type(lib) == "table" then
				WindUI = lib
				break
			else
				lastErr = tostring(lib)
			end
		else
			lastErr = tostring(body)
		end
	end

	if not WindUI then
		warn("[SambungKata] WindUI gagal dimuat: " .. tostring(lastErr))
		return
	end
end

-- Kata darurat (100% terverifikasi KBBI untuk setiap huruf A-Z)
local EMERGENCY_WORDS = {
	a = { "ada", "akan", "anak", "atas", "adat", "akal", "alam", "ambil", "angin", "asli" },
	b = { "baru", "bisa", "buat", "baik", "bagi", "bawa", "beda", "beri", "bukan", "bulan" },
	c = { "cara", "coba", "cari", "cerita", "cukup", "calon", "cabang", "cahaya", "cepat", "cuaca" },
	d = { "dari", "dalam", "dapat", "darah", "dasar", "daya", "depan", "demi", "dekat", "desa" },
	e = { "enak", "emas", "elang", "empat", "ekor", "efek", "edisi", "ekonomi", "ejaan", "elok" },
	f = { "fakta", "fisik", "fungsi", "faktor", "forum", "formal", "fokus", "foto", "fase", "figur" },
	g = { "guna", "guru", "gaya", "gerak", "gambar", "garis", "ganti", "gabung", "ganda", "gagal" },
	h = { "hal", "hari", "hasil", "hidup", "harga", "huruf", "hutan", "harap", "hakim", "halus" },
	i = { "itu", "ini", "ikut", "ingin", "ingat", "ilmu", "iman", "indah", "izin", "ikat" },
	j = { "juga", "jadi", "jalan", "jauh", "jenis", "jelas", "jumlah", "jawab", "jiwa", "jaga" },
	k = { "kali", "kata", "kita", "kerja", "karena", "kuat", "kunci", "kulit", "kalau", "kabar" },
	l = { "lalu", "lebih", "lain", "langkah", "lihat", "luar", "lagi", "lokasi", "lahir", "lemah" },
	m = { "maka", "masa", "mau", "milik", "mulai", "malam", "mata", "modal", "masuk", "masih" },
	n = { "nama", "negara", "nilai", "nyata", "nafas", "nalar", "niat", "naik", "normal", "nusa" },
	o = { "oleh", "orang", "obat", "objek", "operasi", "optimal", "otak", "olah", "omong", "opsi" },
	p = { "pada", "para", "pagi", "punya", "pakai", "pikir", "pola", "peran", "pesan", "perlu" },
	q = { "qari", "qariah", "qasar", "qasidah", "qanun", "qada", "qalbu", "qiraah" },
	r = { "rasa", "rata", "rakyat", "ruang", "rencana", "riset", "risiko", "rubah", "rapi", "ramai" },
	s = { "satu", "sudah", "sama", "semua", "sebuah", "sistem", "situasi", "sisi", "sakit", "saran" },
	t = { "tapi", "tidak", "tahun", "tempat", "tugas", "tujuan", "teknik", "tanda", "tepat", "terus" },
	u = { "untuk", "uang", "usaha", "utama", "urusan", "unit", "upaya", "ulang", "umum", "ungkap" },
	v = { "visi", "valid", "variasi", "versi", "verbal", "vital", "virtual", "vaksin", "vektor", "volume" },
	w = { "waktu", "wajib", "warga", "wilayah", "wajar", "warisan", "warna", "wanita", "wahana", "wacana" },
	x = { "xilofon", "xenia", "xenofobia", "xenolit", "xantena", "xantofil" },
	y = { "yang", "yaitu", "yakni", "yakin", "yayasan", "yudisial", "yatim", "yodium", "yunior" },
	z = { "zakat", "zona", "zaman", "ziarah", "zalim", "zahir", "zabur", "zaitun" },
}

-- Kata kunci penolakan: dipisahkan antara "sudah dipakai" vs "tidak valid"
local REJECT_USED_KEYWORDS = {
	"sudah dipakai",
	"sudah digunakan",
	"telah dipakai",
	"telah digunakan",
	"already used",
	"kata yang sama",
	"kata duplikat",
	"duplicate",
}

local REJECT_INVALID_KEYWORDS = {
	"tidak valid",
	"kata salah",
	"wrong",
	"invalid",
	"kata tidak",
	"tidak ditemukan",
	"tidak terdaftar",
	"bukan kata",
	"kata gagal",
	"salah kata",
	"tidak ada",
	"kata anda",
	"not found",
	"not in dictionary",
	"terlalu pendek",
	"too short",
	"harus diawali",
	"must start with",
	"tidak sesuai",
}

local SUSPICIOUS_PATTERNS = {
	"^.?$",
	"([qwxz]){3,}",
	"^[^aiueo]+$",
	"[bcdfghjklmnpqrstvwxyz]{5,}",
}

-- Daftar label UI umum agar fallback deteksi Method 3/4 tidak salah membaca tombol lobby/HUD
local IGNORED_UI_WORDS = {
	PLAY = true, SHOP = true, MENU = true, SKIP = true, PASS = true, STOP = true,
	EXIT = true, CHAT = true, BACK = true, JOIN = true, HELP = true, INFO = true,
	HOME = true, MUTE = true, AUTO = true, WIN = true, LOSE = true, AFK = true,
	VIP = true, NEW = true, PRO = true, LOBBY = true, READY = true, START = true,
	CLOSE = true, NEXT = true, DONE = true, SEND = true, OK = true, YES = true,
	NO = true, BUY = true, SELL = true, GIFT = true, CODE = true, FREE = true,
	NEWS = true, VOTE = true, KICK = true, TEAM = true, SOLO = true, DUO = true,
	GAME = true, TIME = true, WAIT = true, GO = true, ROUND = true, SCORE = true,
	RANK = true, BEST = true, TOP = true, KILL = true, DEAD = true, LIVE = true,
	HOST = true, ROOM = true, HIDE = true, SHOW = true, SAVE = true, LOAD = true,
	EDIT = true, COPY = true, LOCK = true, OPEN = true, TIPS = true, RULE = true,
	RULES = true, STATS = true, SKIN = true, SKINS = true, STORE = true, TRADE = true,
	QUEST = true, DAILY = true, CLAIM = true, BONUS = true, LUCKY = true, SPIN = true,
	COINS = true, CASH = true, GEMS = true, GOLD = true, XP = true, LVL = true,
	LEVEL = true, MAX = true, MIN = true, ON = true, OFF = true, MAIN = true,
	MULAI = true, KELUAR = true, TOKO = true, SKOR = true, WAKTU = true, RONDE = true,
	KALAH = true, MENANG = true, SIAP = true, TUTUP = true, BUKA = true, KIRIM = true,
	HAPUS = true, RESET = true, ULANG = true, LANJUT = true, TUNGGU = true,
}

local IGNORED_SCREEN_GUI_PREFIXES = {
	"WindUI",
	"LynxGui",
	"Chat",
	"BubbleChat",
	"Freecam",
	"Topbar",
	"RobloxGui",
	"Backpack",
	"PlayerList",
}

local SINGLE_SUFFIX_OPTIONS = {
	"A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
	"N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
}

local DOUBLE_SUFFIX_OPTIONS = {
	"AH", "UH", "KS", "IA", "IO", "OI", "IF", "NG", "NY", "KH", "SY", "AX", "EX", "IX", "OX", "UX",
}

local KEYCODE_MAP = {
	a = Enum.KeyCode.A, b = Enum.KeyCode.B, c = Enum.KeyCode.C, d = Enum.KeyCode.D,
	e = Enum.KeyCode.E, f = Enum.KeyCode.F, g = Enum.KeyCode.G, h = Enum.KeyCode.H,
	i = Enum.KeyCode.I, j = Enum.KeyCode.J, k = Enum.KeyCode.K, l = Enum.KeyCode.L,
	m = Enum.KeyCode.M, n = Enum.KeyCode.N, o = Enum.KeyCode.O, p = Enum.KeyCode.P,
	q = Enum.KeyCode.Q, r = Enum.KeyCode.R, s = Enum.KeyCode.S, t = Enum.KeyCode.T,
	u = Enum.KeyCode.U, v = Enum.KeyCode.V, w = Enum.KeyCode.W, x = Enum.KeyCode.X,
	y = Enum.KeyCode.Y, z = Enum.KeyCode.Z,
}

local SPEED_PRESETS = {
	["Slow (Santai)"] = { delay = 0.19, hold = 0.018 },
	["Natural (Rekomendasi)"] = { delay = 0.065, hold = 0.012 },
	["Fast (Cepat)"] = { delay = 0.025, hold = 0.010 },
	["Ultra (Sangat Cepat)"] = { delay = 0.012, hold = 0.008 },
	["Instant (Kilat)"] = { delay = 0.004, hold = 0.005 },
}

local STRATEGY_MODES = {
	"Balanced (Rekomendasi)",
	"Killer / Trap Lawan",
	"Safe / Anti-Reject",
	"Kata Panjang (Max Skor)",
	"Fast (Tercepat)",
}

local WATCHDOG_TIMEOUT = 14
local MAX_INDEX_PREFIX_LEN = 4

-- State Kamus & Index
local allWords = {}
local wordSet = {}        -- word -> tier (1 = KBBI Core, 2 = KBBI Extra)
local validKbbiWords = {} -- word -> true jika lolos filter kualitas
local prefixIndex = {}    -- prefix (len 1..4) -> { word1, word2, ... } (Tier 1 di depan!)
local prefixUnusedCount = {}     -- prefix -> jumlah kata unused (real-time O(1))
local corePrefixUnusedCount = {} -- prefix -> jumlah kata Tier 1 unused (real-time O(1))

-- State Permainan
local usedWords = {}          -- kata yang sudah dipakai di match ini
local rejectedBlacklist = {}  -- kata yang ditolak server sebagai tidak valid (permanen per sesi)
local usedCount = 0
local coreWordCount = 0
local extraWordCount = 0

local isAlive = true
local dictLoaded = false
local isLoadingDict = false
local isTyping = false
local stopRequested = false
local typingStartTime = nil
local dictSourceSummary = "Belum dimuat"

-- Pengaturan User
local autoDetectEnabled = true
local autoTypeEnabled = true
local autoRetryEnabled = true
local humanizeTyping = true
local useExtraDict = true
local predictFallbackEnabled = false
local debugLogEnabled = false

local currentSpeedName = "Natural (Rekomendasi)"
local currentStrategy = "Balanced (Rekomendasi)"
local startDelayMs = 180
local maxRetries = 6

local filter1 = {} -- [char_lower] = true
local filter2 = {} -- [suffix2_lower] = true

local lastDetectedPrefix = ""
local lastDetectTime = 0
local lastTypedWord = nil
local lastTurnSucceeded = false
local lastSearchBestWord = nil
local lastSearchPrefix = nil
local typedCharCount = 0

local totalScore = 0
local successCount = 0
local rejectedCount = 0

-- UI References
local statusUI = {
	paragStatus = nil,
	paragDetect = nil,
	paragWords = nil,
	paragStats = nil,
	paragDictInfo = nil,
}

-- Logging & Safe UI helpers
local function debugLog(msg)
	if debugLogEnabled then
		print("[SambungKata] " .. tostring(msg))
	end
end

local function safeSetDesc(paragraph, text)
	if not isAlive or not paragraph then
		return
	end
	pcall(function()
		paragraph:SetDesc(tostring(text))
	end)
end

local function notify(title, content, duration, icon)
	if not isAlive or not WindUI then
		return
	end
	pcall(function()
		WindUI:Notify({
			Title = title or "Sambung Kata",
			Content = tostring(content or ""),
			Duration = duration or 3,
			Icon = icon or "sparkles",
		})
	end)
end

local function formatNumber(num)
	local str = tostring(math.floor(tonumber(num) or 0))
	local rem = #str % 3
	if rem == 0 then
		rem = 3
	end
	local result = string.sub(str, 1, rem)
	for i = rem + 1, #str, 3 do
		result = result .. "." .. string.sub(str, i, i + 2)
	end
	return result
end

local function startsWith(str, prefix)
	return string.sub(str, 1, #prefix) == prefix
end

local function getSuffix(word, len)
	return #word < len and word or string.sub(word, -len)
end

local function isVowel(ch)
	return ch == "a" or ch == "i" or ch == "u" or ch == "e" or ch == "o"
end

local function isSuspicious(word)
	if #word < 2 then
		return true
	end
	for _, pattern in ipairs(SUSPICIOUS_PATTERNS) do
		if word:match(pattern) then
			return true
		end
	end
	local vowelCount = 0
	for i = 1, #word do
		if isVowel(string.sub(word, i, i)) then
			vowelCount = vowelCount + 1
		end
	end
	if vowelCount == 0 then
		return true
	end
	if #word >= 4 and (vowelCount / #word) < 0.18 then
		return true
	end
	return false
end

local function hasActiveFilter()
	for _, active in pairs(filter1) do
		if active then
			return true
		end
	end
	for _, active in pairs(filter2) do
		if active then
			return true
		end
	end
	return false
end

local function matchesSuffixFilter(word)
	local len = #word
	if len >= 2 then
		local s2 = string.sub(word, -2)
		if filter2[s2] then
			return true
		end
	end
	if len >= 1 then
		local s1 = string.sub(word, -1)
		if filter1[s1] then
			return true
		end
	end
	return false
end

-- Real-time counter untuk jumlah kata tersisa per prefix (O(1))
local function adjustPrefixCounters(word, delta)
	local tier = wordSet[word]
	if not tier then
		return
	end
	local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
	for len = 1, maxLen do
		local p = string.sub(word, 1, len)
		if prefixUnusedCount[p] then
			prefixUnusedCount[p] = math.max(0, prefixUnusedCount[p] + delta)
		end
		if tier == 1 and corePrefixUnusedCount[p] then
			corePrefixUnusedCount[p] = math.max(0, corePrefixUnusedCount[p] + delta)
		end
	end
end

local function markWordUsed(word)
	if not word or word == "" then
		return
	end
	word = word:lower()
	if not usedWords[word] then
		usedWords[word] = true
		usedCount = usedCount + 1
		if not rejectedBlacklist[word] then
			adjustPrefixCounters(word, -1)
		end
	end
end

local function markWordBlacklisted(word)
	if not word or word == "" then
		return
	end
	word = word:lower()
	if not rejectedBlacklist[word] then
		rejectedBlacklist[word] = true
		if not usedWords[word] then
			adjustPrefixCounters(word, -1)
		end
	end
end

local function rebuildUnusedCounters()
	prefixUnusedCount = {}
	corePrefixUnusedCount = {}
	for p, list in pairs(prefixIndex) do
		local totalAvail = 0
		local coreAvail = 0
		for _, w in ipairs(list) do
			if not usedWords[w] and not rejectedBlacklist[w] then
				totalAvail = totalAvail + 1
				if wordSet[w] == 1 then
					coreAvail = coreAvail + 1
				end
			end
		end
		prefixUnusedCount[p] = totalAvail
		corePrefixUnusedCount[p] = coreAvail
	end
end

local function countOptionsForPrefix(prefix)
	prefix = prefix:lower()
	if #prefix <= MAX_INDEX_PREFIX_LEN then
		return corePrefixUnusedCount[prefix] or prefixUnusedCount[prefix] or 0
	end
	local bucket = prefixIndex[string.sub(prefix, 1, MAX_INDEX_PREFIX_LEN)]
	if not bucket then
		return 0
	end
	local cnt = 0
	for _, w in ipairs(bucket) do
		if startsWith(w, prefix) and not usedWords[w] and not rejectedBlacklist[w] then
			cnt = cnt + 1
		end
	end
	return cnt
end

local function getDifficultyLabel(count)
	if count == 0 then
		return "SKAKMAT (0 opsi!)"
	elseif count <= 4 then
		return "Sangat Susah"
	elseif count <= 15 then
		return "Susah"
	elseif count <= 45 then
		return "Sedang"
	else
		return "Mudah"
	end
end

-- Build index non-blocking (yield tiap 15.000 kata supaya tidak freeze/lag)
local function buildIndex()
	prefixIndex = {}
	prefixUnusedCount = {}
	corePrefixUnusedCount = {}
	validKbbiWords = {}

	-- Pastikan Tier 1 (KBBI Utama) selalu masuk bucket duluan sebelum Tier 2
	for tierPass = 1, 2 do
		local processed = 0
		for _, word in ipairs(allWords) do
			if wordSet[word] == tierPass then
				if not isSuspicious(word) then
					validKbbiWords[word] = true
				end
				local maxLen = math.min(MAX_INDEX_PREFIX_LEN, #word)
				local isAvail = (not usedWords[word]) and (not rejectedBlacklist[word])
				for len = 1, maxLen do
					local p = string.sub(word, 1, len)
					local bucket = prefixIndex[p]
					if not bucket then
						bucket = {}
						prefixIndex[p] = bucket
						prefixUnusedCount[p] = 0
						corePrefixUnusedCount[p] = 0
					end
					bucket[#bucket + 1] = word
					if isAvail then
						prefixUnusedCount[p] = prefixUnusedCount[p] + 1
						if tierPass == 1 then
							corePrefixUnusedCount[p] = corePrefixUnusedCount[p] + 1
						end
					end
				end
				processed = processed + 1
				if processed % 15000 == 0 then
					task.wait()
				end
			end
		end
	end
end

-- Ambil bucket mentah untuk prefix panjang berapa pun
local function getRawBucket(prefix)
	if #prefix <= MAX_INDEX_PREFIX_LEN then
		return prefixIndex[prefix] or {}
	end
	local base = prefixIndex[string.sub(prefix, 1, MAX_INDEX_PREFIX_LEN)]
	if not base then
		return {}
	end
	local narrowed = {}
	for _, w in ipairs(base) do
		if startsWith(w, prefix) then
			narrowed[#narrowed + 1] = w
		end
	end
	return narrowed
end

-- Filter kandidat dengan dukungan Tier, Filter Akhiran, dan panjang > #prefix
local function getCandidates(prefix, opts)
	opts = opts or {}
	prefix = prefix:lower()
	local bucket = getRawBucket(prefix)
	if #bucket == 0 then
		return {}
	end

	local prefixLen = #prefix
	local maxTier = opts.maxTier or (useExtraDict and 2 or 1)
	local allowSuspicious = opts.allowSuspicious == true
	local useFilter = (not opts.ignoreFilter) and hasActiveFilter()
	local tempSkip = opts.tempSkip or {}

	local matched = {}
	local fallback = {}

	for _, word in ipairs(bucket) do
		-- Harus lebih panjang dari prefix supaya ada huruf yang diketik!
		if #word > prefixLen and not usedWords[word] and not rejectedBlacklist[word] and not tempSkip[word] then
			local tier = wordSet[word] or 2
			if tier <= maxTier then
				if allowSuspicious or validKbbiWords[word] then
					if useFilter then
						if matchesSuffixFilter(word) then
							matched[#matched + 1] = word
						else
							fallback[#fallback + 1] = word
						end
					else
						matched[#matched + 1] = word
					end
				end
			end
		end
	end

	if useFilter then
		return matched, fallback
	end
	return matched, {}
end

-- Mesin Penilaian Kata Multi-Strategi (Real-Time Unused Opponent Options)
local function scoreWord(word, strategy)
	strategy = strategy or currentStrategy
	local score = 0
	local len = #word
	local tier = wordSet[word] or 2
	local isValid = validKbbiWords[word] == true

	-- Bonus akurasi kamus (Tier 1 KBBI Utama jauh lebih jarang ditolak server!)
	if tier == 1 then
		score = score + 55
	else
		score = score + 10
	end
	if isValid then
		score = score + 25
	end

	local suffix2 = getSuffix(word, 2):lower()
	local suffix1 = getSuffix(word, 1):lower()
	local opts2 = countOptionsForPrefix(suffix2)
	local opts1 = countOptionsForPrefix(suffix1)

	if strategy == "Safe / Anti-Reject" then
		-- Prioritas kata KBBI sehari-hari paling aman (4-8 huruf, struktur vokal bagus)
		if tier == 1 then
			score = score + 60
		end
		if len >= 4 and len <= 8 then
			score = score + 45
		elseif len >= 3 and len <= 10 then
			score = score + 25
		elseif len >= 12 then
			score = score - 20
		end
		-- Hindari huruf langka di dalam kata
		if not word:match("[qwxz]") then
			score = score + 20
		end
		if opts2 <= 10 then
			score = score + 15
		end
		return score
	end

	if strategy == "Kata Panjang (Max Skor)" then
		if len >= 10 and len <= 16 then
			score = score + len * 12
		elseif len > 16 then
			score = score + 160 + (len - 16) * 4
		else
			score = score + len * 6
		end
		if opts2 == 0 then
			score = score + 90
		elseif opts2 <= 5 then
			score = score + 45
		end
		return score
	end

	if strategy == "Killer / Trap Lawan" then
		-- Jebakan agresif berdasarkan jumlah sisa opsi lawan secara real-time
		if opts2 == 0 then
			score = score + 320
		elseif opts2 <= 2 then
			score = score + 200
		elseif opts2 <= 5 then
			score = score + 130
		elseif opts2 <= 12 then
			score = score + 75
		elseif opts2 <= 30 then
			score = score + 30
		end

		if opts1 == 0 then
			score = score + 160
		elseif opts1 <= 5 then
			score = score + 95
		elseif opts1 <= 20 then
			score = score + 45
		end

		if len >= 5 and len <= 10 then
			score = score + 15
		end
		return score
	end

	-- Default: Balanced (Rekomendasi)
	if len >= 5 and len <= 9 then
		score = score + 24
	elseif len >= 10 and len <= 13 then
		score = score + 16
	elseif len >= 4 and len < 5 then
		score = score + 12
	elseif len >= 14 then
		score = score + 6
	else
		score = score + 3
	end

	if opts2 == 0 then
		score = score + 220
	elseif opts2 <= 2 then
		score = score + 120
	elseif opts2 <= 6 then
		score = score + 70
	elseif opts2 <= 18 then
		score = score + 35
	elseif opts2 <= 45 then
		score = score + 14
	end

	if opts1 == 0 then
		score = score + 80
	elseif opts1 <= 8 then
		score = score + 35
	elseif opts1 <= 25 then
		score = score + 15
	end

	-- Sedikit penalti untuk kata super pendek 2 huruf agar lebih aman
	if len <= 2 then
		score = score - 25
	end

	return score
end

-- Pilih kata terbaik dengan stratified sampling merata di seluruh alfabet (FIX bug hanya cek 100 kata 'aa/ab'!)
local function pickBestWord(candidates, strategy)
	local total = #candidates
	if total == 0 then
		return nil, 0
	end

	strategy = strategy or currentStrategy
	if strategy == "Fast (Tercepat)" then
		-- Pilih cepat dari Tier 1 valid secara acak di 30 kandidat teratas supaya natural
		local pool = {}
		local lim = math.min(total, 60)
		for i = 1, lim do
			local w = candidates[i]
			if wordSet[w] == 1 and validKbbiWords[w] then
				pool[#pool + 1] = w
				if #pool >= 12 then
					break
				end
			end
		end
		if #pool > 0 then
			local chosen = pool[math.random(1, #pool)]
			return chosen, scoreWord(chosen, strategy)
		end
		return candidates[1], scoreWord(candidates[1], strategy)
	end

	local maxEval = 450
	local bestWords = {}
	local bestScore = -math.huge

	local function evaluate(w)
		local s = scoreWord(w, strategy)
		if s > bestScore then
			bestScore = s
			bestWords = { w }
		elseif s == bestScore and #bestWords < 8 then
			bestWords[#bestWords + 1] = w
		end
	end

	if total <= maxEval then
		for i = 1, total do
			evaluate(candidates[i])
		end
	else
		-- Stratified sampling merata dari awal sampai akhir array (mencakup a..z!)
		local step = total / maxEval
		local offset = math.random() * step
		for k = 0, maxEval - 1 do
			local idx = math.floor(1 + offset + k * step)
			if idx > total then
				idx = total
			end
			evaluate(candidates[idx])
		end
	end

	if #bestWords == 0 then
		return candidates[1], 0
	end
	local picked = bestWords[math.random(1, #bestWords)]
	return picked, bestScore
end

-- Sistem Anti-Bengong 5 Level (Diperbaiki urutannya: JANGAN reset usedWords sebelum relaksasi filter!)
local function findBestWordForExactPrefix(prefix, tempSkip)
	prefix = prefix:lower()
	local hasFilter = hasActiveFilter()

	-- Level 1: KBBI Utama (Tier 1) + Filter Akhiran aktif (jika ada)
	local cands1 = getCandidates(prefix, {
		maxTier = 1,
		ignoreFilter = false,
		allowSuspicious = false,
		tempSkip = tempSkip,
	})
	if #cands1 > 0 then
		local w, sc = pickBestWord(cands1)
		return w, prefix, 1, sc
	end

	-- Level 2: KBBI Utama (Tier 1), abaikan filter akhiran jika sebelumnya aktif
	if hasFilter then
		local cands2 = getCandidates(prefix, {
			maxTier = 1,
			ignoreFilter = true,
			allowSuspicious = false,
			tempSkip = tempSkip,
		})
		if #cands2 > 0 then
			local w, sc = pickBestWord(cands2)
			return w, prefix, 2, sc
		end
	end

	-- Level 3: Perluas ke Kamus Tambahan (Tier 2) jika diaktifkan (tetap hormati usedWords & blacklist)
	if useExtraDict then
		local cands3 = getCandidates(prefix, {
			maxTier = 2,
			ignoreFilter = false,
			allowSuspicious = false,
			tempSkip = tempSkip,
		})
		if #cands3 == 0 and hasFilter then
			cands3 = getCandidates(prefix, {
				maxTier = 2,
				ignoreFilter = true,
				allowSuspicious = false,
				tempSkip = tempSkip,
			})
		end
		if #cands3 > 0 then
			local w, sc = pickBestWord(cands3)
			return w, prefix, 3, sc
		end
	end

	-- Level 4: Relaksasi penuh (izinkan kata non-standar / mencurigakan, tetap hindari blacklist)
	local cands4 = getCandidates(prefix, {
		maxTier = 2,
		ignoreFilter = true,
		allowSuspicious = true,
		tempSkip = tempSkip,
	})
	if #cands4 > 0 then
		local w, sc = pickBestWord(cands4)
		return w, prefix, 4, sc
	end

	-- Level 5: Emergency KBBI hardcoded + Auto-reset usedWords khusus prefix ini (TANPA menghapus rejectedBlacklist!)
	local firstChar = string.sub(prefix, 1, 1)
	local emergencyList = EMERGENCY_WORDS[firstChar] or {}
	for _, w in ipairs(emergencyList) do
		if #w > #prefix and startsWith(w, prefix) and not rejectedBlacklist[w] and not tempSkip[w] then
			usedWords[w] = nil
			return w, prefix, 5, 50
		end
	end

	-- Auto-reset usedWords untuk prefix ini saja jika benar-benar habis semua kata
	local bucket = getRawBucket(prefix)
	local resetCnt = 0
	for _, w in ipairs(bucket) do
		if usedWords[w] and not rejectedBlacklist[w] and #w > #prefix then
			usedWords[w] = nil
			usedCount = math.max(0, usedCount - 1)
			adjustPrefixCounters(w, 1)
			resetCnt = resetCnt + 1
		end
	end
	if resetCnt > 0 then
		safeSetDesc(statusUI.paragStatus, "Auto-reset " .. resetCnt .. " kata terpakai untuk prefix: " .. prefix:upper())
		local retryCands = getCandidates(prefix, {
			maxTier = 2,
			ignoreFilter = true,
			allowSuspicious = true,
			tempSkip = tempSkip,
		})
		if #retryCands > 0 then
			local w, sc = pickBestWord(retryCands)
			return w, prefix, 5, sc
		end
	end

	return nil, nil, 0, 0
end

local function findBestWord(prefix, tempSkip)
	prefix = prefix:lower():gsub("[^a-z]", "")
	if #prefix == 0 then
		return nil, nil, 0, 0
	end

	-- Selalu cari kecocokan PENUH prefix dulu (FIX bug downgrade 'ng' -> 'n'!)
	local w, matched, lvl, sc = findBestWordForExactPrefix(prefix, tempSkip)
	if w then
		return w, matched, lvl, sc
	end

	-- Hanya jika prefix hasil deteksi panjang (>= 4 huruf) dan tidak ada di kamus sama sekali,
	-- coba potong bertahap sebagai fallback darurat
	if #prefix >= 4 then
		for len = #prefix - 1, 1, -1 do
			local sub = string.sub(prefix, 1, len)
			local w2, m2, l2, s2 = findBestWordForExactPrefix(sub, tempSkip)
			if w2 then
				return w2, m2, l2, s2
			end
		end
	end

	return nil, nil, 0, 0
end

-- Virtual Keyboard Helpers (Humanized & Error-Safe)
local function getTypingTimings()
	local preset = SPEED_PRESETS[currentSpeedName] or SPEED_PRESETS["Natural (Rekomendasi)"]
	local delay = preset.delay
	local hold = preset.hold
	if humanizeTyping and delay >= 0.015 then
		delay = delay * (0.75 + math.random() * 0.5)
		hold = hold * (0.8 + math.random() * 0.45)
	end
	return delay, hold
end

local function pressChar(ch)
	local keyCode = KEYCODE_MAP[ch:lower()]
	if not keyCode then
		return false
	end
	local _, hold = getTypingTimings()
	local ok = pcall(function()
		VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		task.wait(hold)
		VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
	end)
	return ok
end

local function pressBackspaces(count)
	if count <= 0 then
		return
	end
	for _ = 1, count do
		if not isAlive then
			break
		end
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Backspace, false, game)
			task.wait(0.01)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Backspace, false, game)
		end)
		task.wait(0.012)
	end
	task.wait(0.05)
end

local function pressEnter()
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		task.wait(0.012)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
	end)
end

local function typeWord(word, prefix)
	local wLower = word:lower()
	local pLower = (prefix or ""):lower()
	local remainder = wLower
	if #pLower > 0 and startsWith(wLower, pLower) then
		remainder = string.sub(wLower, #pLower + 1)
	end

	if #remainder == 0 then
		return 0, ""
	end

	local count = 0
	for i = 1, #remainder do
		if stopRequested or not isAlive then
			break
		end
		local ch = string.sub(remainder, i, i)
		if pressChar(ch) then
			count = count + 1
		end
		local delay = getTypingTimings()
		task.wait(delay)
	end
	return count, remainder
end

-- GUI Scanner Helpers (Anti-RichText, ScreenGui.Enabled check, Ignore WindUI/System GUIs)
local function shouldIgnoreScreenGui(gui)
	if not gui or not gui:IsA("ScreenGui") then
		return true
	end
	if gui.Enabled == false then
		return true
	end
	local name = gui.Name or ""
	for _, prefix in ipairs(IGNORED_SCREEN_GUI_PREFIXES) do
		if startsWith(name, prefix) then
			return true
		end
	end
	return false
end

local function isGuiVisible(obj)
	local current = obj
	while current do
		if current:IsA("GuiObject") then
			if current.Visible == false then
				return false
			end
		elseif current:IsA("ScreenGui") then
			return current.Enabled ~= false
		end
		current = current.Parent
	end
	return true
end

local function getCleanText(obj)
	local ok, txt = pcall(function()
		local ct = obj.ContentText
		if type(ct) == "string" and #ct > 0 then
			return ct
		end
		return obj.Text
	end)
	if not ok or type(txt) ~= "string" then
		return ""
	end
	-- Bersihkan sisa tag RichText jika masih ada dan trim spasi
	txt = txt:gsub("<[^>]+>", "")
	txt = txt:match("^%s*(.-)%s*$") or ""
	return txt
end

local function getTextObjects(root)
	local results = {}
	local ok, descendants = pcall(function()
		return root:GetDescendants()
	end)
	if not ok or type(descendants) ~= "table" then
		return results
	end
	for _, obj in ipairs(descendants) do
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			results[#results + 1] = obj
		end
	end
	return results
end

-- Deteksi popup penolakan dan klasifikasi penyebabnya ("used" vs "invalid")
local function detectRejectionPopup()
	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if not shouldIgnoreScreenGui(gui) then
			for _, obj in ipairs(getTextObjects(gui)) do
				if isGuiVisible(obj) then
					local clean = getCleanText(obj)
					if #clean >= 4 then
						local lowerText = clean:lower()
						for _, kw in ipairs(REJECT_USED_KEYWORDS) do
							if lowerText:find(kw, 1, true) then
								return true, "used", clean
							end
						end
						for _, kw in ipairs(REJECT_INVALID_KEYWORDS) do
							if lowerText:find(kw, 1, true) then
								return true, "invalid", clean
							end
						end
					end
				end
			end
		end
	end
	return false, nil, nil
end

-- Catat kata yang baru saja dimainkan lawan jika muncul di HUD game
local function scanOpponentWords(textObjs)
	for _, obj in ipairs(textObjs) do
		if isGuiVisible(obj) then
			local txt = getCleanText(obj)
			if #txt >= 6 and #txt <= 64 then
				local lowerTxt = txt:lower()
				local prevWord = lowerTxt:match("kata%s+sebelumnya%s*:?%s*([a-z]+)")
					or lowerTxt:match("kata%s+terakhir%s*:?%s*([a-z]+)")
					or lowerTxt:match("last%s+word%s*:?%s*([a-z]+)")
					or lowerTxt:match("sebelumnya%s*:%s*([a-z]+)")
				if prevWord and #prevWord >= 2 and wordSet[prevWord] and not usedWords[prevWord] then
					markWordUsed(prevWord)
					debugLog("Catat kata lawan: " .. prevWord:upper())
				end
			end
		end
	end
end

local function isValidPrefixCandidate(txt, strictFilter)
	if type(txt) ~= "string" then
		return false
	end
	local len = #txt
	if len < 1 or len > 5 then
		return false
	end
	if not txt:match("^%a+$") then
		return false
	end
	if strictFilter and IGNORED_UI_WORDS[txt:upper()] then
		return false
	end
	return true
end

-- Deteksi prefix saat ini dari PlayerGui (mempertahankan 4 metode asli + perbaikan RichText & anti-false-positive)
local function detectCurrentPrefix()
	local detected = nil

	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if not shouldIgnoreScreenGui(gui) then
			local textObjs = getTextObjects(gui)
			scanOpponentWords(textObjs)
			local anchorObj = nil

			-- Method 1: Cari "hurufnya adalah ..." / "kata dimulai dengan ..."
			for _, obj in ipairs(textObjs) do
				if isGuiVisible(obj) then
					local txt = getCleanText(obj)
					local lowerTxt = txt:lower()
					if lowerTxt:find("hurufnya%s+adalah")
						or lowerTxt:find("kata%s+dimulai%s+dengan")
						or lowerTxt:find("mulai%s+dengan")
						or lowerTxt:find("start%s+with")
					then
						anchorObj = obj
						local found = txt:match("[Hh]urufnya%s+adalah%s*:?%s*(%a+)")
							or txt:match("[Dd]imulai%s+dengan%s*:?%s*(%a+)")
							or txt:match("[Mm]ulai%s+dengan%s*:?%s*(%a+)")
							or txt:match("[Ss]tart%s+with%s*:?%s*(%a+)")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							break
						end
						found = txt:match("%s(%a+)%s*$")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							break
						end
						break
					end
				end
			end

			-- Cek sibling & ancestor dari label anchor Method 1
			if anchorObj and not detected then
				local parent = anchorObj.Parent
				if parent then
					for _, child in ipairs(parent:GetChildren()) do
						if child ~= anchorObj and (child:IsA("TextLabel") or child:IsA("TextButton")) and isGuiVisible(child) then
							local txt = getCleanText(child)
							if isValidPrefixCandidate(txt, true) then
								detected = txt:upper()
								break
							end
						end
					end
				end

				if not detected then
					local ancestor = anchorObj.Parent
					for _ = 1, 4 do
						if not ancestor or ancestor:IsA("ScreenGui") then
							break
						end
						ancestor = ancestor.Parent
						if ancestor then
							for _, desc in ipairs(ancestor:GetDescendants()) do
								if desc ~= anchorObj and (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isGuiVisible(desc) then
									local txt = getCleanText(desc)
									if isValidPrefixCandidate(txt, true) then
										detected = txt:upper()
										break
									end
								end
							end
							if detected then
								break
							end
						end
					end
				end
			end

			-- Method 2: Cari "Huruf: XXX" / "Awalan: XXX" / "Letter: XXX"
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txt = getCleanText(obj)
						local found = txt:match("[Hh]uruf%s*:%s*(%a+)")
							or txt:match("[Hh]uruf%s+[Aa]wal%s*:?%s*(%a+)")
							or txt:match("[Aa]walan%s*:%s*(%a+)")
							or txt:match("[Ll]etter%s*:%s*(%a+)")
						if isValidPrefixCandidate(found, false) then
							detected = found:upper()
							break
						end
					end
				end
			end

			-- Method 3: Cari di sekitar "waktu bermain"
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txtLower = getCleanText(obj):lower()
						if txtLower:find("waktu bermain", 1, true) then
							local ancestor = obj.Parent
							for _ = 1, 4 do
								if not ancestor or ancestor:IsA("ScreenGui") then
									break
								end
								ancestor = ancestor.Parent
								if ancestor then
									for _, desc in ipairs(ancestor:GetDescendants()) do
										if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isGuiVisible(desc) then
											local t = getCleanText(desc)
											local isBigText = (desc.TextSize and desc.TextSize >= 20)
												or (desc.TextScaled and desc.AbsoluteSize and desc.AbsoluteSize.Y >= 24)
											if isValidPrefixCandidate(t, true) and isBigText then
												detected = t:upper()
												break
											end
										end
									end
									if detected then
										break
									end
								end
							end
							break
						end
					end
				end
			end

			-- Method 4: Fallback huruf kapital besar (TextSize >= 30, disaring dari tombol lobby/HUD)
			if not detected then
				for _, obj in ipairs(textObjs) do
					if isGuiVisible(obj) then
						local txt = getCleanText(obj)
						if txt:match("^%u+$") and #txt >= 1 and #txt <= 4 and not IGNORED_UI_WORDS[txt] then
							local isLarge = (obj.TextSize and obj.TextSize >= 30)
								or (obj.TextScaled and obj.AbsoluteSize and obj.AbsoluteSize.Y >= 36)
							if isLarge then
								detected = txt
								break
							end
						end
					end
				end
			end

			if detected then
				break
			end
		end
	end

	return detected
end

-- Dictionary Loader (GitHub raw + local cache opsional)
local function addWord(word, tier)
	if type(word) ~= "string" then
		return false
	end
	word = word:lower():match("^%s*(.-)%s*$") or ""
	if #word >= 2 and word:match("^[a-z]+$") then
		local existingTier = wordSet[word]
		if not existingTier then
			wordSet[word] = tier
			allWords[#allWords + 1] = word
			if tier == 1 then
				coreWordCount = coreWordCount + 1
			else
				extraWordCount = extraWordCount + 1
			end
			return true
		elseif tier < existingTier then
			-- Upgrade ke Tier 1 jika sebelumnya di Tier 2
			wordSet[word] = tier
			coreWordCount = coreWordCount + 1
			extraWordCount = math.max(0, extraWordCount - 1)
		end
	end
	return false
end

local function loadSingleDictionary(src, bypassCache)
	local body = nil
	local fromCache = false

	if not bypassCache and src.cacheFile then
		body = readCache(src.cacheFile)
		if body then
			fromCache = true
		end
	end

	if not body then
		local ok, fetched = safeHttpGet(src.url)
		if not ok or type(fetched) ~= "string" or #fetched < 10 then
			return 0, false, false
		end
		body = fetched
		if src.cacheFile then
			writeCache(src.cacheFile, body)
		end
	end

	local added = 0
	local lineCount = 0
	for line in body:gmatch("[^\r\n]+") do
		if addWord(line, src.tier) then
			added = added + 1
		end
		lineCount = lineCount + 1
		if lineCount % 25000 == 0 then
			task.wait()
		end
	end

	return added, true, fromCache
end

local function loadAllDictionaries(bypassCache)
	if isLoadingDict then
		return
	end
	isLoadingDict = true
	dictLoaded = false

	allWords = {}
	wordSet = {}
	coreWordCount = 0
	extraWordCount = 0

	local loadedSources = 0
	local cacheHits = 0

	for _, src in ipairs(DICTIONARY_SOURCES) do
		safeSetDesc(statusUI.paragStatus, "Memuat " .. src.name .. "...")
		local added, ok, fromCache = loadSingleDictionary(src, bypassCache)
		if ok then
			loadedSources = loadedSources + 1
			if fromCache then
				cacheHits = cacheHits + 1
			end
			debugLog(src.name .. ": +" .. formatNumber(added) .. (fromCache and " (cache)" or " (GitHub)"))
		else
			notify("Kamus", "Gagal memuat " .. src.name .. ", cek koneksi internet.", 3, "triangle-alert")
		end
		task.wait(0.05)
	end

	-- Pastikan seluruh kata darurat selalu tersedia sebagai Tier 1
	for _, list in pairs(EMERGENCY_WORDS) do
		for _, w in ipairs(list) do
			addWord(w, 1)
		end
	end

	safeSetDesc(statusUI.paragStatus, "Membangun index " .. formatNumber(#allWords) .. " kata...")
	buildIndex()

	dictLoaded = #allWords > 0
	isLoadingDict = false

	local srcLabel = cacheHits == loadedSources and loadedSources > 0 and "Cache Lokal (Cepat)" or "GitHub (" .. REPO_OWNER .. "/" .. REPO_NAME .. ")"
	dictSourceSummary = string.format(
		"Total: %s kata unik\nKBBI Utama (Tier 1): %s kata\nKBBI Tambahan (Tier 2): %s kata\nSumber: %s",
		formatNumber(#allWords),
		formatNumber(coreWordCount),
		formatNumber(extraWordCount),
		srcLabel
	)
	safeSetDesc(statusUI.paragDictInfo, dictSourceSummary)

	if loadedSources > 0 then
		safeSetDesc(statusUI.paragStatus, "Siap! " .. formatNumber(#allWords) .. " kata (" .. formatNumber(coreWordCount) .. " KBBI Utama).")
		notify("Sambung Kata Siap!", formatNumber(#allWords) .. " kata dimuat (" .. srcLabel .. ")", 4, "check")
	else
		safeSetDesc(statusUI.paragStatus, "Mode Offline: menggunakan " .. formatNumber(#allWords) .. " kata darurat.")
		notify("Mode Offline", "Kamus GitHub gagal dimuat. Kata darurat aktif.", 4, "wifi-off")
	end
end

-- Core Auto-Type Engine dengan Multi-Signal Verification
local function forceReset()
	isTyping = false
	stopRequested = false
	typingStartTime = nil
	if typedCharCount > 0 then
		local cnt = typedCharCount
		typedCharCount = 0
		task.spawn(function()
			pressBackspaces(cnt)
		end)
	end
end

local function updateStatsDisplay(lastWord)
	if not statusUI.paragStats then
		return
	end
	if not lastWord then
		safeSetDesc(
			statusUI.paragStats,
			"Skor: " .. totalScore
				.. " | Terpakai: " .. usedCount
				.. "\nBerhasil: " .. successCount
				.. " | Ditolak: " .. rejectedCount
		)
		return
	end

	local suffix2 = getSuffix(lastWord, 2)
	local nextOpts = countOptionsForPrefix(suffix2)
	safeSetDesc(
		statusUI.paragStats,
		"Terakhir: " .. lastWord:upper()
			.. "\nLawan berikut: '" .. suffix2:upper() .. "...' (" .. nextOpts .. " opsi - " .. getDifficultyLabel(nextOpts) .. ")"
			.. "\nSkor: " .. totalScore .. " | Terpakai: " .. usedCount
			.. "\nBerhasil: " .. successCount .. " | Ditolak: " .. rejectedCount
	)
end

local function attemptTypeWord(word, prefix, expectedPrefixUpper)
	safeSetDesc(statusUI.paragStatus, "Mengetik: " .. word:upper())

	if typedCharCount > 0 then
		pressBackspaces(typedCharCount + 1)
		typedCharCount = 0
	end

	-- Delay awal kecil agar listener input game siap menerima ketikan
	if startDelayMs > 0 then
		local waited = 0
		local targetSec = startDelayMs / 1000
		while waited < targetSec do
			if stopRequested or not isAlive then
				return "stopped", nil
			end
			task.wait(0.03)
			waited = waited + 0.03
		end
	end

	local count, remainder = typeWord(word, prefix)
	if stopRequested or not isAlive then
		typedCharCount = count
		return "stopped", nil
	end
	if count == 0 then
		return "rejected", "invalid"
	end

	typedCharCount = count
	task.wait(0.07)
	pressEnter()

	-- Multi-signal verification polling (maks ~0.60 detik, langsung lanjut jika sukses!)
	local pollDuration = 0.60
	local elapsed = 0
	local confirmedAccepted = false
	local sameEndingAsPrefix = expectedPrefixUpper
		and #expectedPrefixUpper > 0
		and getSuffix(word:lower(), #expectedPrefixUpper) == expectedPrefixUpper:lower()

	while elapsed < pollDuration do
		if stopRequested or not isAlive then
			return "stopped", nil
		end
		task.wait(0.05)
		elapsed = elapsed + 0.05

		-- Sinyal 1: Popup penolakan eksplisit dari game
		if autoRetryEnabled then
			local rejected, reason, rawMsg = detectRejectionPopup()
			if rejected then
				debugLog("Popup tolak (" .. tostring(reason) .. "): " .. tostring(rawMsg))
				task.wait(0.08)
				pressBackspaces(typedCharCount + 2)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", reason or "invalid"
			end
		end

		-- Sinyal 2: Prefix di UI berubah atau hilang -> kata DITERIMA!
		if expectedPrefixUpper and elapsed >= 0.25 then
			local nowPrefix = detectCurrentPrefix()
			if nowPrefix ~= expectedPrefixUpper then
				local lateRej, lateReason = detectRejectionPopup()
				if autoRetryEnabled and lateRej then
					task.wait(0.08)
					pressBackspaces(typedCharCount + 2)
					typedCharCount = 0
					rejectedCount = rejectedCount + 1
					return "rejected", lateReason or "invalid"
				end
				confirmedAccepted = true
				break
			end
		end

		-- Sinyal 3: TextBox fokus sudah kosong setelah Enter -> diterima!
		if elapsed >= 0.15 then
			local okTb, tb = pcall(function()
				return UserInputService:GetFocusedTextBox()
			end)
			if okTb and tb and tb.Text == "" then
				confirmedAccepted = true
				break
			end
		end
	end

	if confirmedAccepted then
		typedCharCount = 0
		return "ok", nil
	end

	-- Cek ulang jika TextBox masih berisi kata yang kita ketik (silent reject)
	if autoRetryEnabled then
		local okTb, tb = pcall(function()
			return UserInputService:GetFocusedTextBox()
		end)
		if okTb and tb and #tb.Text > 0 then
			local tbLower = tb.Text:lower()
			if tbLower:find(remainder, 1, true) or tbLower:find(word:lower(), 1, true) then
				debugLog("Silent reject (TextBox masih terisi): " .. word)
				pressBackspaces(typedCharCount + 2)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", "invalid"
			end
		end

		-- Jika prefix masih SAMA PERSIS setelah 0.72 detik dan akhiran kata kita BUKAN prefix itu -> silent reject!
		if expectedPrefixUpper and not sameEndingAsPrefix then
			task.wait(0.12)
			local recheckPrefix = detectCurrentPrefix()
			if recheckPrefix == expectedPrefixUpper then
				debugLog("Silent reject (prefix tidak berubah): " .. word)
				pressBackspaces(typedCharCount + 2)
				typedCharCount = 0
				rejectedCount = rejectedCount + 1
				return "rejected", "invalid"
			end
		end
	end

	typedCharCount = 0
	return "ok", nil
end

local function autoTypeWithRetry(prefix, explicitWord)
	if not dictLoaded or not isAlive then
		return
	end

	if isTyping then
		stopRequested = true
		local waited = 0
		repeat
			task.wait(0.05)
			waited = waited + 0.05
		until not isTyping or waited > 4
		if isTyping then
			forceReset()
		end
	end

	isTyping = true
	stopRequested = false
	lastTurnSucceeded = false
	typingStartTime = tick()

	local expectedPrefixUpper = prefix:upper()

	task.spawn(function()
		local attempts = 0
		local succeeded = false
		local tempSkip = {}

		while attempts < maxRetries and not stopRequested and isAlive do
			attempts = attempts + 1

			local word, matchedPrefix, level, score
			if attempts == 1 and explicitWord and #explicitWord > #prefix then
				word = explicitWord:lower()
				matchedPrefix = prefix:lower()
				level = 0
				score = scoreWord(word)
			else
				word, matchedPrefix, level, score = findBestWord(prefix, tempSkip)
			end

			if not word then
				safeSetDesc(statusUI.paragStatus, "Tidak ada kata tersedia untuk: " .. expectedPrefixUpper)
				break
			end

			tempSkip[word] = true

			local suffix2 = getSuffix(word, 2):lower()
			local oppOpts = countOptionsForPrefix(suffix2)
			local tierTag = (wordSet[word] == 1) and "[KBBI]" or "[EXT]"
			local levelTag = level > 0 and ("L" .. level) or "Manual"
			local attemptNote = attempts > 1 and (" | Retry #" .. attempts) or ""

			safeSetDesc(
				statusUI.paragWords,
				word:upper() .. " " .. tierTag .. " (" .. levelTag .. ", Skor: " .. math.floor(score or 0) .. ")"
					.. "\nPrefix: " .. (matchedPrefix or prefix):upper() .. attemptNote
					.. "\nSisa opsi lawan ('" .. suffix2:upper() .. "'): " .. oppOpts .. " (" .. getDifficultyLabel(oppOpts) .. ")"
			)

			local result, rejectReason = attemptTypeWord(word, matchedPrefix, expectedPrefixUpper)
			if result == "ok" then
				markWordUsed(word)
				lastTypedWord = word
				totalScore = totalScore + #word
				successCount = successCount + 1

				updateStatsDisplay(word)
				safeSetDesc(statusUI.paragStatus, "Berhasil: " .. word:upper())
				succeeded = true
				lastTurnSucceeded = true
				break
			elseif result == "rejected" then
				if rejectReason == "used" then
					markWordUsed(word)
					safeSetDesc(statusUI.paragStatus, "Sudah dipakai: " .. word:upper() .. " -> cari kata lain...")
				else
					markWordBlacklisted(word)
					safeSetDesc(statusUI.paragStatus, "Ditolak: " .. word:upper() .. " (di-blacklist) -> retry...")
				end
				updateStatsDisplay(lastTypedWord)
				task.wait(0.20)
			elseif result == "stopped" then
				safeSetDesc(statusUI.paragStatus, "Pengetikan dihentikan.")
				break
			end
		end

		if not succeeded and not stopRequested and isAlive then
			safeSetDesc(statusUI.paragStatus, "Menyerah setelah " .. attempts .. " percobaan untuk: " .. expectedPrefixUpper)
		end

		isTyping = false
		stopRequested = false
		typingStartTime = nil
	end)
end

-- ============================================================================
-- WINDUI INTERFACE (100% Open Source & Free)
-- ============================================================================
local Window = WindUI:CreateWindow({
	Title = "Sambung Kata Helper",
	Author = "Open Source • " .. REPO_OWNER .. "/" .. REPO_NAME,
	Folder = "SambungKata_OpenSource",
	Icon = "book-open",
	Theme = "Dark",
	Size = UDim2.fromOffset(580, 440),
	ToggleKey = Enum.KeyCode.RightControl,
	NewElements = true,
	HideSearchBar = false,
	OpenButton = {
		Title = "Sambung Kata",
		Icon = "book-open",
		CornerRadius = UDim.new(1, 0),
		StrokeThickness = 2,
		Enabled = true,
		Draggable = true,
		OnlyMobile = false,
		Scale = 0.55,
		Color = ColorSequence.new(
			Color3.fromHex("#38BDF8"),
			Color3.fromHex("#6366F1")
		),
	},
})

pcall(function()
	Window:Tag({
		Title = "v" .. SCRIPT_VERSION .. " FREE",
		Icon = "github",
		Color = Color3.fromHex("#10B981"),
		Border = true,
	})
end)

-- TAB 1: UTAMA
local MainTab = Window:Tab({
	Title = "Utama",
	Icon = "house",
	Border = true,
})

local StatusSection = MainTab:Section({
	Title = "Monitor Live",
	Opened = true,
})

statusUI.paragStatus = StatusSection:Paragraph({
	Title = "Status Sistem",
	Desc = "Menyiapkan kamus KBBI...",
})

statusUI.paragDetect = StatusSection:Paragraph({
	Title = "Deteksi Huruf",
	Desc = "Menunggu giliran / huruf dari game...",
})

statusUI.paragWords = StatusSection:Paragraph({
	Title = "Kata Dipilih",
	Desc = "-",
})

statusUI.paragStats = StatusSection:Paragraph({
	Title = "Statistik & Rantai Kata",
	Desc = "Skor: 0 | Terpakai: 0\nBerhasil: 0 | Ditolak: 0",
})

local EngineSection = MainTab:Section({
	Title = "Mesin Auto-Type",
	Opened = true,
})

EngineSection:Toggle({
	Title = "Auto Detect Huruf",
	Desc = "Membaca otomatis huruf awal dari UI game Sambung Kata.",
	Value = true,
	Callback = function(v)
		autoDetectEnabled = v
		if not v then
			lastDetectedPrefix = ""
			safeSetDesc(statusUI.paragDetect, "Deteksi dimatikan.")
		end
	end,
})

EngineSection:Toggle({
	Title = "Auto Type Otomatis",
	Desc = "Langsung mengetik & mengirim kata terbaik saat huruf terdeteksi.",
	Value = true,
	Callback = function(v)
		autoTypeEnabled = v
		safeSetDesc(statusUI.paragStatus, v and "Auto Type aktif." or "Auto Type dimatikan (mode saran saja).")
	end,
})

EngineSection:Toggle({
	Title = "Auto Retry Kata Ditolak",
	Desc = "Otomatis hapus, blacklist kata invalid, dan coba kata lain jika ditolak.",
	Value = true,
	Callback = function(v)
		autoRetryEnabled = v
	end,
})

EngineSection:Toggle({
	Title = "Humanize Ketikan (Anti-Robot)",
	Desc = "Menambahkan variasi kecepatan ketik agar terlihat seperti manusia.",
	Value = true,
	Callback = function(v)
		humanizeTyping = v
	end,
})

EngineSection:Toggle({
	Title = "Gunakan Kamus Tambahan (Tier 2)",
	Desc = "Pakai 30rb+ kata tambahan jika KBBI Utama habis (matikan untuk akurasi 100% KBBI).",
	Value = true,
	Callback = function(v)
		useExtraDict = v
	end,
})

EngineSection:Toggle({
	Title = "Prediksi Otomatis (Fallback)",
	Desc = "Hanya aktifkan jika UI game tidak terdeteksi otomatis (default: mati).",
	Value = false,
	Callback = function(v)
		predictFallbackEnabled = v
	end,
})

local TimingSection = MainTab:Section({
	Title = "Kecepatan & Timing",
	Opened = true,
})

TimingSection:Dropdown({
	Title = "Kecepatan Mengetik",
	Desc = "Atur jeda antar huruf saat auto-type.",
	Values = {
		"Slow (Santai)",
		"Natural (Rekomendasi)",
		"Fast (Cepat)",
		"Ultra (Sangat Cepat)",
		"Instant (Kilat)",
	},
	Value = currentSpeedName,
	Callback = function(selected)
		if type(selected) == "string" and SPEED_PRESETS[selected] then
			currentSpeedName = selected
		end
	end,
})

TimingSection:Slider({
	Title = "Delay Awal Sebelum Ketik (ms)",
	Desc = "Jeda setelah huruf muncul agar input game siap (hindari huruf pertama hilang).",
	Step = 10,
	IsTooltip = true,
	Value = {
		Min = 0,
		Max = 1500,
		Default = startDelayMs,
	},
	Callback = function(val)
		local num = tonumber(val)
		if num then
			startDelayMs = math.clamp(math.floor(num), 0, 1500)
		end
	end,
})

TimingSection:Slider({
	Title = "Batas Maksimal Retry",
	Desc = "Jumlah percobaan ulang otomatis jika kata ditolak server.",
	Step = 1,
	IsTooltip = true,
	Value = {
		Min = 1,
		Max = 12,
		Default = maxRetries,
	},
	Callback = function(val)
		local num = tonumber(val)
		if num then
			maxRetries = math.clamp(math.floor(num), 1, 12)
		end
	end,
})

local ControlSection = MainTab:Section({
	Title = "Kontrol Cepat",
	Opened = true,
})

ControlSection:Button({
	Title = "Ketik Kata Terbaik Sekarang",
	Desc = "Trigger manual menggunakan huruf terakhir yang terdeteksi.",
	Icon = "send",
	Callback = function()
		if not dictLoaded then
			notify("Sambung Kata", "Kamus masih dimuat, tunggu sebentar.", 2, "clock")
			return
		end
		if isTyping then
			notify("Sambung Kata", "Sedang mengetik kata...", 2, "loader")
			return
		end
		local activePrefix = detectCurrentPrefix() or lastDetectedPrefix
		if not activePrefix or activePrefix == "" then
			notify("Sambung Kata", "Belum ada huruf yang terdeteksi.", 2, "circle-alert")
			return
		end
		lastDetectedPrefix = activePrefix
		autoTypeWithRetry(activePrefix:lower())
	end,
})

ControlSection:Button({
	Title = "Stop Typing",
	Desc = "Hentikan paksa proses mengetik saat ini.",
	Icon = "square",
	Callback = function()
		stopRequested = true
		safeSetDesc(statusUI.paragStatus, "Pengetikan dihentikan paksa.")
	end,
})

ControlSection:Button({
	Title = "Hapus Kata di Input",
	Desc = "Kirim Backspace sesuai jumlah huruf yang terakhir diketik.",
	Icon = "delete",
	Callback = function()
		if isTyping then
			notify("Sambung Kata", "Tunggu proses ketik selesai atau tekan Stop.", 2, "clock")
			return
		end
		if typedCharCount > 0 then
			local cnt = typedCharCount
			typedCharCount = 0
			task.spawn(function()
				pressBackspaces(cnt)
				safeSetDesc(statusUI.paragStatus, "Berhasil menghapus " .. cnt .. " huruf.")
			end)
		else
			notify("Sambung Kata", "Tidak ada sisa huruf di input.", 2, "info")
		end
	end,
})

ControlSection:Button({
	Title = "Reset Kata Terpakai (Match Baru)",
	Desc = "Kosongkan riwayat kata match ini (tetap simpan blacklist kata invalid).",
	Icon = "rotate-ccw",
	Callback = function()
		usedWords = {}
		usedCount = 0
		totalScore = 0
		successCount = 0
		rejectedCount = 0
		lastDetectedPrefix = ""
		lastTypedWord = nil
		rebuildUnusedCounters()
		updateStatsDisplay(nil)
		safeSetDesc(statusUI.paragStatus, "Siap untuk match baru! Blacklist invalid tetap tersimpan.")
		notify("Match Baru", "Kata terpakai berhasil direset.", 2, "check")
	end,
})

ControlSection:Button({
	Title = "Reset Blacklist Saja",
	Desc = "Hapus daftar kata yang pernah ditolak server.",
	Icon = "eraser",
	Callback = function()
		rejectedBlacklist = {}
		rebuildUnusedCounters()
		notify("Blacklist", "Blacklist kata ditolak dikosongkan.", 2, "check")
	end,
})

-- TAB 2: STRATEGI & FILTER
do
local StrategyTab = Window:Tab({
	Title = "Strategi & Filter",
	Icon = "sliders-horizontal",
	Border = true,
})

local ModeSection = StrategyTab:Section({
	Title = "Strategi Pemilihan Kata",
	Opened = true,
})

ModeSection:Dropdown({
	Title = "Mode Strategi",
	Desc = "Pilih gaya bermain AI saat memilih kata dari kamus.",
	Values = STRATEGY_MODES,
	Value = currentStrategy,
	Callback = function(selected)
		if type(selected) == "string" then
			currentStrategy = selected
			safeSetDesc(statusUI.paragStatus, "Strategi diubah: " .. selected)
		end
	end,
})

ModeSection:Paragraph({
	Title = "Sistem Anti-Bengong 5 Level (Upgraded)",
	Desc = "Level 1: KBBI Utama (Tier 1) + Filter Akhiran aktif\n"
		.. "Level 2: KBBI Utama (Tier 1), relaksasi filter akhiran\n"
		.. "Level 3: Perluas ke Kamus Tambahan (Tier 2)\n"
		.. "Level 4: Izinkan kata langka/non-standar\n"
		.. "Level 5: Kata Darurat KBBI & auto-reset prefix\n\n"
		.. "Kata ditolak server dipisah otomatis:\n"
		.. "• 'Sudah dipakai' -> masuk riwayat match\n"
		.. "• 'Tidak valid' -> blacklist permanen sesi ini",
})

local FilterSection = StrategyTab:Section({
	Title = "Filter Akhiran Kata",
	Opened = true,
})

local dropdownFilter1 = FilterSection:Dropdown({
	Title = "Filter Akhiran 1 Huruf",
	Desc = "Prioritaskan kata yang berakhiran huruf tertentu (bisa pilih banyak).",
	Values = SINGLE_SUFFIX_OPTIONS,
	Value = {},
	Multi = true,
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(selected)
		filter1 = {}
		if type(selected) == "table" then
			for _, item in ipairs(selected) do
				local s = type(item) == "table" and item.Title or item
				if type(s) == "string" and #s == 1 then
					filter1[s:lower()] = true
				end
			end
		end
	end,
})

local dropdownFilter2 = FilterSection:Dropdown({
	Title = "Filter Akhiran 2 Huruf",
	Desc = "Prioritaskan akhiran 2 huruf sulit seperti KS, IF, NG, UH, OX, dll.",
	Values = DOUBLE_SUFFIX_OPTIONS,
	Value = {},
	Multi = true,
	AllowNone = true,
	SearchBarEnabled = true,
	Callback = function(selected)
		filter2 = {}
		if type(selected) == "table" then
			for _, item in ipairs(selected) do
				local s = type(item) == "table" and item.Title or item
				if type(s) == "string" and #s == 2 then
					filter2[s:lower()] = true
				end
			end
		end
	end,
})

FilterSection:Button({
	Title = "Preset Jebakan Susah (X, Z, Q, V, F, KS, IF)",
	Desc = "Aktifkan kombinasi akhiran paling mematikan untuk lawan.",
	Icon = "zap",
	Callback = function()
		pcall(function()
			dropdownFilter1:Select({ "X", "Z", "Q", "V", "F" })
			dropdownFilter2:Select({ "KS", "IF", "EX", "OX", "UX" })
		end)
		filter1 = { x = true, z = true, q = true, v = true, f = true }
		filter2 = { ks = true, ["if"] = true, ex = true, ox = true, ux = true }
		notify("Preset Aktif", "Filter jebakan huruf susah diaktifkan!", 3, "zap")
	end,
})

FilterSection:Button({
	Title = "Bersihkan Semua Filter Akhiran",
	Desc = "Matikan seluruh filter akhiran 1 & 2 huruf.",
	Icon = "x",
	Callback = function()
		filter1 = {}
		filter2 = {}
		pcall(function()
			dropdownFilter1:Select({})
			dropdownFilter2:Select({})
		end)
		notify("Filter Direset", "Semua filter akhiran dimatikan.", 2, "check")
	end,
})
end

-- TAB 3: KAMUS & ANALISIS
do
local DictTab = Window:Tab({
	Title = "Kamus & Analisis",
	Icon = "search",
	Border = true,
})

local SearchSection = DictTab:Section({
	Title = "Pencarian Manual",
	Opened = true,
})

local paragSearch = SearchSection:Paragraph({
	Title = "Hasil Pencarian",
	Desc = "Ketik prefix (mis: KA, NG, BER) untuk melihat top 12 rekomendasi kata.",
})

SearchSection:Input({
	Title = "Cari Kata berdasarkan Prefix",
	Placeholder = "Contoh: ka, ng, str...",
	Value = "",
	Callback = function(input)
		if not dictLoaded or type(input) ~= "string" then
			return
		end
		input = input:lower():gsub("[^a-z]", "")
		if #input < 1 then
			lastSearchBestWord = nil
			lastSearchPrefix = nil
			safeSetDesc(paragSearch, "Masukkan minimal 1 huruf.")
			return
		end

		local results = getCandidates(input, { maxTier = 1, ignoreFilter = false, allowSuspicious = false })
		if #results == 0 then
			results = getCandidates(input, { maxTier = 2, ignoreFilter = true, allowSuspicious = true })
		end
		if #results == 0 then
			lastSearchBestWord = nil
			lastSearchPrefix = nil
			safeSetDesc(paragSearch, "Tidak ditemukan kata untuk prefix: " .. input:upper())
			return
		end

		-- Evaluasi hingga 500 kandidat tersebar agar hasil pencarian akurat & bebas lag
		local scored = {}
		local total = #results
		local maxSample = math.min(total, 500)
		local step = total / maxSample
		for k = 0, maxSample - 1 do
			local idx = math.min(total, math.floor(1 + k * step))
			local w = results[idx]
			scored[#scored + 1] = { word = w, score = scoreWord(w) }
		end
		table.sort(scored, function(a, b)
			return a.score > b.score
		end)

		lastSearchBestWord = scored[1] and scored[1].word or nil
		lastSearchPrefix = input

		local lines = {}
		for i = 1, math.min(12, #scored) do
			local w = scored[i].word
			local s2 = getSuffix(w, 2)
			local opp = countOptionsForPrefix(s2)
			local tag = (wordSet[w] == 1) and "KBBI" or "EXT"
			lines[#lines + 1] = string.format("%d. %s [%s] (Skor %d | Lawan: %d)", i, w:upper(), tag, math.floor(scored[i].score), opp)
		end

		safeSetDesc(paragSearch, "Ditemukan " .. formatNumber(total) .. " kata untuk '" .. input:upper() .. "':\n" .. table.concat(lines, "\n"))
	end,
})

SearchSection:Button({
	Title = "Ketik Hasil #1 dari Pencarian",
	Desc = "Langsung ketik kata peringkat #1 dari hasil pencarian di atas.",
	Icon = "keyboard",
	Callback = function()
		if not lastSearchBestWord or not lastSearchPrefix then
			notify("Pencarian", "Cari prefix terlebih dahulu.", 2, "info")
			return
		end
		autoTypeWithRetry(lastSearchPrefix, lastSearchBestWord)
	end,
})

local AnalysisSection = DictTab:Section({
	Title = "Analisis Kata",
	Opened = true,
})

local paragAnalysis = AnalysisSection:Paragraph({
	Title = "Hasil Analisis",
	Desc = "Masukkan kata untuk mengecek status KBBI, skor, dan sisa opsi lawan.",
})

AnalysisSection:Input({
	Title = "Analisis Kata",
	Placeholder = "Masukkan kata lengkap...",
	Value = "",
	Callback = function(input)
		if not dictLoaded or type(input) ~= "string" then
			return
		end
		input = input:lower():gsub("[^a-z]", "")
		if #input < 2 then
			return
		end
		local tier = wordSet[input]
		local dictLabel = tier == 1 and "ADA di KBBI Utama (Tier 1)"
			or (tier == 2 and "ADA di Kamus Tambahan (Tier 2)" or "TIDAK ada di kamus")
		local stateLabel = rejectedBlacklist[input] and "DI-BLACKLIST"
			or (usedWords[input] and "SUDAH DIPAKAI" or "TERSEDIA")
		local sc = tier and math.floor(scoreWord(input)) or 0
		local s2 = getSuffix(input, 2)
		local s1 = getSuffix(input, 1)
		local opp2 = countOptionsForPrefix(s2)
		local opp1 = countOptionsForPrefix(s1)

		safeSetDesc(
			paragAnalysis,
			"Kata: " .. input:upper() .. " (" .. #input .. " huruf)"
				.. "\nKamus: " .. dictLabel
				.. "\nStatus: " .. stateLabel .. " | Skor (" .. currentStrategy .. "): " .. sc
				.. "\nAkhiran '" .. s2:upper() .. "': " .. opp2 .. " opsi (" .. getDifficultyLabel(opp2) .. ")"
				.. "\nAkhiran '" .. s1:upper() .. "': " .. opp1 .. " opsi"
		)
	end,
})

local DictManageSection = DictTab:Section({
	Title = "Manajemen Kamus",
	Opened = true,
})

statusUI.paragDictInfo = DictManageSection:Paragraph({
	Title = "Informasi Kamus",
	Desc = dictSourceSummary,
})

DictManageSection:Button({
	Title = "Reload Kamus dari GitHub (Update Terbaru)",
	Desc = "Unduh ulang kamus terbaru dari GitHub tanpa cache lokal.",
	Icon = "refresh-cw",
	Callback = function()
		if isLoadingDict then
			notify("Kamus", "Kamus sedang dimuat...", 2, "loader")
			return
		end
		task.spawn(function()
			loadAllDictionaries(true)
		end)
	end,
})
end

-- TAB 4: PENGATURAN & INFO
do
local SettingsTab = Window:Tab({
	Title = "Pengaturan",
	Icon = "settings",
	Border = true,
})

local UiSection = SettingsTab:Section({
	Title = "Tampilan & Kontrol UI",
	Opened = true,
})

UiSection:Keybind({
	Title = "Tombol Buka/Tutup UI",
	Desc = "Shortcut keyboard untuk menyembunyikan atau menampilkan jendela.",
	Value = "RightControl",
	Callback = function(keyName)
		pcall(function()
			if type(keyName) == "string" and Enum.KeyCode[keyName] then
				Window:SetToggleKey(Enum.KeyCode[keyName])
			end
		end)
	end,
})

UiSection:Dropdown({
	Title = "Tema WindUI",
	Desc = "Ubah warna tema tampilan interface.",
	Values = {
		"Dark",
		"Midnight",
		"Indigo",
		"Sky",
		"Emerald",
		"Violet",
		"Rose",
		"Crimson",
		"Amber",
		"Plant",
		"Monokai Pro",
		"Cotton Candy",
		"Light",
	},
	Value = "Dark",
	Callback = function(themeName)
		pcall(function()
			WindUI:SetTheme(themeName)
		end)
	end,
})

UiSection:Toggle({
	Title = "Debug Log (Console F9)",
	Desc = "Cetak log deteksi, kata lawan, dan retry di konsol F9.",
	Value = false,
	Callback = function(v)
		debugLogEnabled = v
	end,
})

local InfoSection = SettingsTab:Section({
	Title = "Tentang & Cleanup",
	Opened = true,
})

InfoSection:Paragraph({
	Title = "Sambung Kata Helper v" .. SCRIPT_VERSION,
	Desc = "100% Gratis & Open Source (MIT License).\nGUI: WindUI oleh Footagesus.\nKamus KBBI teroptimasi (Tier 1 + Tier 2) langsung dari GitHub:\n" .. REPO_URL,
	Buttons = {
		{
			Title = "Salin Link GitHub",
			Icon = "copy",
			Callback = function()
				if type(setclipboard) == "function" then
					pcall(setclipboard, REPO_URL)
					notify("GitHub", "Link repository disalin ke clipboard!", 2, "check")
				else
					notify("GitHub", REPO_URL, 4, "link")
				end
			end,
		},
	},
})

InfoSection:Button({
	Title = "Tutup & Hentikan Script (Destroy)",
	Desc = "Menghentikan seluruh background loop dan menghapus UI secara bersih.",
	Color = Color3.fromHex("#EF4444"),
	Icon = "power",
	Callback = function()
		if type(_G._SambungKataCleanup) == "function" then
			_G._SambungKataCleanup()
		end
	end,
})
end

-- Pilih tab Utama saat awal dibuka
pcall(function()
	MainTab:Select()
end)

-- Cleanup hook saat Window dihancurkan atau script dijalankan ulang
local function cleanup()
	if not isAlive then
		return
	end
	isAlive = false
	stopRequested = true
	isTyping = false
	typingStartTime = nil
	pcall(function()
		if Window and Window.Destroy then
			Window:Destroy()
		end
	end)
end

_G._SambungKataCleanup = cleanup
pcall(function()
	Window:OnDestroy(function()
		isAlive = false
		stopRequested = true
		isTyping = false
		typingStartTime = nil
	end)
end)

-- ============================================================================
-- BACKGROUND TASKS
-- ============================================================================

-- Task 1: Watchdog Anti-Macet
task.spawn(function()
	while isAlive do
		task.wait(2.5)
		if not isAlive then
			break
		end
		if isTyping and typingStartTime and (tick() - typingStartTime) > WATCHDOG_TIMEOUT then
			safeSetDesc(statusUI.paragStatus, "Watchdog: pengetikan macet > " .. WATCHDOG_TIMEOUT .. "d, reset paksa!")
			forceReset()
			lastDetectedPrefix = ""
		end
	end
end)

-- Task 2: Loop Auto-Detect & Auto-Type
task.spawn(function()
	while isAlive do
		if dictLoaded and autoDetectEnabled and not isTyping then
			local okDet, detected = pcall(detectCurrentPrefix)
			if not okDet then
				detected = nil
			end

			local now = tick()
			local shouldTrigger = detected
				and detected ~= ""
				and (detected ~= lastDetectedPrefix or (now - lastDetectTime) > 3.5)

			-- Prediksi fallback opsional (DEFAULT MATI agar tidak mengetik saat giliran lawan!)
			if not shouldTrigger and predictFallbackEnabled and not detected and lastTypedWord and (now - lastDetectTime) > 3.5 then
				local predicted = getSuffix(lastTypedWord, 2):upper()
				if predicted ~= lastDetectedPrefix then
					detected = predicted
					shouldTrigger = true
					safeSetDesc(statusUI.paragDetect, "Prediksi fallback: " .. predicted)
				end
			end

			if shouldTrigger and detected then
				lastDetectedPrefix = detected
				lastDetectTime = now
				safeSetDesc(statusUI.paragDetect, "Terdeteksi: " .. detected)

				if autoTypeEnabled then
					autoTypeWithRetry(detected:lower())

					local waited = 0
					repeat
						task.wait(0.1)
						waited = waited + 0.1
					until not isTyping or not isAlive or waited > (WATCHDOG_TIMEOUT + 4)

					if not isAlive then
						break
					end
					if isTyping then
						forceReset()
						safeSetDesc(statusUI.paragStatus, "Loop timeout, direset otomatis.")
					end

					task.wait(0.45)
					if lastTurnSucceeded then
						lastDetectedPrefix = ""
						lastDetectTime = 0
					else
						lastDetectTime = tick()
					end
				else
					-- Mode saran saja (tampilkan kata terbaik tanpa mengetik)
					local w, _, lvl, sc = findBestWord(detected:lower())
					if w then
						local s2 = getSuffix(w, 2):lower()
						local opp = countOptionsForPrefix(s2)
						local tag = (wordSet[w] == 1) and "[KBBI]" or "[EXT]"
						safeSetDesc(
							statusUI.paragWords,
							"Saran: " .. w:upper() .. " " .. tag .. " (L" .. lvl .. ", Skor " .. math.floor(sc or 0) .. ")"
								.. "\nLawan ('" .. s2:upper() .. "'): " .. opp .. " opsi (" .. getDifficultyLabel(opp) .. ")"
						)
					end
				end
			end
		end
		task.wait(0.22)
	end
end)

-- Task 3: Muat Kamus KBBI dari GitHub (atau cache lokal)
task.spawn(function()
	loadAllDictionaries(false)
end)
