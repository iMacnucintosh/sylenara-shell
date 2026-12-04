import QtQuick
import QtTest
import "../../modules/launcher/math.js" as MathExpr

// What the launcher takes for a sum (and shows in its result card) and what it leaves to the app search
TestCase {
    name: "LauncherMath"

    function test_sums() {
        compare(MathExpr.expression("3*3"), "3*3");
        compare(MathExpr.expression(" 10 / 3 "), "10 / 3");
        compare(MathExpr.expression("2^10"), "2^10");
        compare(MathExpr.expression("3,5*2"), "3,5*2");
        compare(MathExpr.expression("(2+3)*4"), "(2+3)*4");
        compare(MathExpr.expression("15%"), "");
        compare(MathExpr.expression("200*15%"), "200*15%");
        compare(MathExpr.expression("-5+2"), "-5+2");
    }

    function test_usualSigns() {
        compare(MathExpr.expression("3x3"), "3*3");
        compare(MathExpr.expression("3 x 4"), "3*4");
        compare(MathExpr.expression("2×4"), "2*4");
        compare(MathExpr.expression("6÷2"), "6/2");
        compare(MathExpr.expression("(1+1)x2"), "(1+1)*2");
    }

    function test_notSums() {
        // Plain searches, a lone number, unfinished sums
        for (const t of ["", "firefox", "3", "2026", "-5", "3+", "3*(", "x3", "3x", "0x1f", "v2", "3 + abc"])
            compare(MathExpr.expression(t), "", `"${t}"`);
    }

    function test_pretty() {
        compare(MathExpr.pretty("3 * 3"), "3 × 3");
        compare(MathExpr.pretty("10 / 3"), "10 ÷ 3");
        compare(MathExpr.pretty("2^10"), "2^10");
    }
}
