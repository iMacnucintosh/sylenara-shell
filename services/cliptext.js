.pragma library

// What a copied text looks like, from its first line (cliphist previews are cut short), for the clipboard's row icon.
// Cheap guesses in order, most specific first; anything else is plain text.
function kind(text) {
    const t = String(text ?? "").trim();
    if (!t.length)
        return "text";
    if (/^(https?|ftp):\/\/\S+$/i.test(t) || /^www\.\S+\.\S+$/i.test(t))
        return "link";
    if (/^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(t))
        return "email";
    if (/^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(t) || /^(rgba?|hsla?)\(\s*[\d.%\s,/]+\)$/i.test(t))
        return "colour";
    if (/^[{[]/.test(t) && /^[{[]\s*([\]}]|"|\{|\[|-?\d|true|false|null)/.test(t))
        return "json";
    if (/^(file:\/\/\/|~\/|\/)[^\s/]+(\/[^\s]*)?$/.test(t))
        return "path";
    if (/^\+?[\d\s().-]{7,}$/.test(t) && (t.match(/\d/g) || []).length >= 7 && /[\s().-]|^\+/.test(t))
        return "phone";
    if (/^-?\d+([.,]\d+)?$/.test(t))
        return "number";
    if (/^(\$ |sudo |git |cd |ls |yay |pacman |systemctl |journalctl |hyprctl |qs |syl |cat |grep |curl |ssh |docker |npm |pip |python3? |fish |bash |sh -c |cp |mv |rm |mkdir |chmod |echo )/.test(t))
        return "command";
    if (/(=>|;\s*$|^\s*(import|export|const|let|var|function|def|class|fn|pub|return|#include)\b|[{}]\s*$|\)\s*\{)/m.test(t))
        return "code";
    return "text";
}

function icon(k) {
    switch (k) {
    case "link":
        return "link";
    case "email":
        return "alternate_email";
    case "colour":
        return "palette";
    case "json":
        return "data_object";
    case "path":
        return "folder";
    case "phone":
        return "call";
    case "number":
        return "pin";
    case "command":
        return "terminal";
    case "code":
        return "code";
    default:
        return "match_case";
    }
}
