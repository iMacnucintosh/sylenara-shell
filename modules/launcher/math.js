.pragma library

// The launcher's search as an expression Qalculate reads, or "" when it is not a sum: digits with an operator
// between two terms, ending in a digit, ")" or "%". "x" between numbers and ×, ÷ are the usual signs for * and /.
function expression(text) {
    let t = String(text ?? "").trim();
    if (!/^[\d\s.,+\-*/^%()x×÷]+$/.test(t))
        return "";
    t = t.replace(/(\d|\))\s*[x×]\s*(?=[\d(])/g, "$1*").replace(/÷/g, "/").replace(/×/g, "*");
    // A binary operator between two terms ("15%" alone is not a sum, "200*15%" is)
    if (/x/.test(t) || !/[\d)%]\s*[+\-*/^]\s*[\d(.,-]/.test(t) || !/[\d)%]$/.test(t))
        return "";
    return t;
}

// What Qalculate read, with the usual signs: "3 * 3" → "3 × 3"
function pretty(expr) {
    return String(expr ?? "").replace(/\s\*\s/g, " × ").replace(/\s\/\s/g, " ÷ ");
}
