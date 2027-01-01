// Üyelik başlangıç/bitiş tarihleri ve hatırlatma günleri için ortak yardımcılar.
// Tarihler 'YYYY-MM-DD' metni olarak tutulur; saat dilimi kayması olmaması için
// doğrudan new Date(metin) ile çevrilmez.

export const DEFAULT_REMINDER_DAYS = [7];
export const REMINDER_DAY_OPTIONS = [0, 1, 2, 3, 4, 5, 6, 7, 10, 14, 30];

export function reminderDayLabel(day) {
    return day === 0 ? 'Bitiş günü' : `${day} gün kala`;
}

export function todayIso() {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
}

export function addDaysIso(iso, days) {
    return new Date(Date.parse(iso) + days * 86400000).toISOString().slice(0, 10);
}

export function formatIsoDate(iso) {
    return iso ? iso.split('-').reverse().join('.') : '-';
}

export function daysUntil(iso) {
    return Math.round((Date.parse(iso) - Date.parse(todayIso())) / 86400000);
}

// Kalan güne göre metin ve renk
export function membershipStatus(endDate) {
    const days = daysUntil(endDate);
    if (days < 0) return { days, text: 'Üyelik süresi doldu', color: '#EF4444', icon: '❌' };
    if (days === 0) return { days, text: 'Üyelik bugün bitiyor', color: '#EF4444', icon: '⏰' };
    if (days <= 3) return { days, text: `Üyeliğin bitmesine ${days} gün kaldı`, color: '#F59E0B', icon: '⏰' };
    if (days <= 7) return { days, text: `Üyeliğin bitmesine ${days} gün kaldı`, color: '#FFD700', icon: '⏰' };
    return { days, text: `Üyeliğin bitmesine ${days} gün kaldı`, color: '#10B981', icon: '📅' };
}

// Hata varsa mesaj, yoksa null
export function validateMembershipDates(start, end) {
    return start && end && end < start ? 'Bitiş tarihi başlangıç tarihinden önce olamaz' : null;
}

export function escapeHtml(value) {
    const div = document.createElement('div');
    div.textContent = value ?? '';
    return div.innerHTML;
}
