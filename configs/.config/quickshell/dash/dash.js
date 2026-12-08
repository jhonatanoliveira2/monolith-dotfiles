.pragma library
// Pure helpers of the dashboard cards (lock screen, desktop widgets): texts and choices that depend only on their
// arguments, so tests/test-shell.sh can check them without a compositor. `lang` is Settings.language ("en" or
// anything else = Brazilian Portuguese). Weeks start on Monday.

const DAYS = {
    en: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"],
    pt: ["Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado"]
}
const MONTHS = {
    en: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
    pt: ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
}

function L(lang) { return lang === "en" ? "en" : "pt" }

// 0 morning (05:00-11:59), 1 afternoon (12:00-17:59), 2 evening / night
function partOfDay(hour) { return hour >= 5 && hour < 12 ? 0 : hour >= 12 && hour < 18 ? 1 : 2 }

function greeting(hour, lang) {
    const t = L(lang) === "en" ? ["Good morning,", "Good afternoon,", "Good evening,"] : ["Bom dia,", "Boa tarde,", "Boa noite,"]
    return t[partOfDay(hour)]
}

// ISO 8601 week number (the week with the year's first Thursday is week 1)
function isoWeek(date) {
    const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()))
    const day = d.getUTCDay() || 7
    d.setUTCDate(d.getUTCDate() + 4 - day)
    const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1))
    return Math.ceil(((d - yearStart) / 86400000 + 1) / 7)
}

function monthName(month, lang) { return MONTHS[L(lang)][month] }
function dayName(weekday, lang) { return DAYS[L(lang)][weekday] }

// "Saturday · 24 October · Week 43" / "Sábado · 24 de outubro · Semana 43" (the Nothing look upper-cases it)
function dateLine(date, lang) {
    const en = L(lang) === "en"
    return dayName(date.getDay(), lang) + " · " + date.getDate() + (en ? " " : " de ") + monthName(date.getMonth(), lang)
        + " · " + (en ? "Week " : "Semana ") + isoWeek(date)
}

// initials of the week, Monday first, and the position of `date` in it (0 = Monday)
function weekLetters(lang) { return L(lang) === "en" ? ["M", "T", "W", "T", "F", "S", "S"] : ["S", "T", "Q", "Q", "S", "S", "D"] }
function weekIndex(date) { return (date.getDay() + 6) % 7 }

function notifText(count, lang) {
    const en = L(lang) === "en"
    if (count <= 0) return en ? "No notifications" : "Sem notificações"
    if (count === 1) return en ? "1 notification" : "1 notificação"
    return count + (en ? " notifications" : " notificações")
}

// the circular gauge: the GPU while it reports a load (awake and readable), else the CPU. -1 = unavailable.
function gauge(s) {
    const gpu = s.gpu >= 0
    return { label: gpu ? "GPU" : "CPU", value: gpu ? s.gpu : Math.max(0, s.cpu), temp: gpu ? s.gpuTemp : s.cpuTemp,
             known: gpu || s.cpu >= 0 }
}

// "15.1G" / "15,1G"
function decimal(text, lang) { return L(lang) === "en" ? String(text) : String(text).replace(".", ",") }

// a reading that may be missing: "—" for -1
function orDash(v, suffix) { return v === undefined || v === null || v < 0 ? "—" : v + (suffix || "") }

// weather cached at `at` (ms) is shown until `maxAge` ms old
function fresh(at, now, maxAge) { return at > 0 && now - at >= 0 && now - at < maxAge }
