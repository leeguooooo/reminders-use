import Foundation

/// Reminders sync through iCloud and show on lock screens, so text that carries
/// a code, a password or a key is refused. Talking about one is fine:
/// "reset the password" passes, "password: hunter2!" does not.
public enum Secrets {
    private static func has(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    public static func found(in text: String) -> Bool {
        let s = text.precomposedStringWithCompatibilityMapping // full-width digits and colons too
        let codeWord = "(验证码|驗證碼|校验码|校驗碼|动态码|動態碼|认证码|認証コード|確認コード|認証番号|ワンタイム|c[oó]digo|\\botp\\b|\\b2fa\\b|passcode|verification|security code|login code|sign-?in code|one-?time)"
        let digits = "(?<![\\d-])(\\d{4,8}|\\d{3}[ -]\\d{3})(?![\\d-])"
        if has(s, codeWord + "[^\\n]{0,24}?" + digits) || has(s, digits + "[^\\n]{0,24}?" + codeWord) { return true }
        // A word for a secret, then a sign, then the value.
        if has(s, "(密码|密碼|口令|密钥|密鑰|パスワード|暗証番号|contrase[nñ]a|clave|password|passwd|\\bpwd\\b|\\bpin\\b|passphrase|secret|token|api[ _-]?key|access[ _-]?key|private[ _-]?key)\\s*(是|为|為|は|is|es|[:=])\\s*[\"'`]?[!-~]{4,}") { return true }
        let shapes = [
            "-----BEGIN [A-Z ]*PRIVATE KEY", "\\bsk-[A-Za-z0-9_-]{16,}", "\\bgh[pousr]_[A-Za-z0-9]{20,}", "\\bgithub_pat_[A-Za-z0-9_]{20,}",
            "\\b(AKIA|ASIA)[A-Z0-9]{16}\\b", "\\bxox[abeprs]-[A-Za-z0-9-]{10,}", "\\bAIza[A-Za-z0-9_-]{30,}", "\\bglpat-[A-Za-z0-9_-]{16,}",
            "\\beyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.", "otpauth://", "[?&](token|code|key|secret|password|sig|signature)=[^&\\s]{8,}", "://[^/\\s:@]+:[^/\\s:@]+@",
        ]
        if shapes.contains(where: { has(s, $0) }) { return true }
        return card(s) || random(s)
    }

    /// 13 to 19 digits that pass the check payment cards use.
    private static func card(_ s: String) -> Bool {
        for m in s.matches(of: /(?:\d[ -]?){12,18}\d/) {
            let d = m.output.compactMap(\.wholeNumberValue)
            var sum = 0
            for (i, n) in d.reversed().enumerated() { sum += i % 2 == 0 ? n : (n * 2 > 9 ? n * 2 - 9 : n * 2) }
            if sum % 10 == 0, Set(d).count > 1, let f = d.first, (2...6).contains(f) { return true }
        }
        return false
    }

    /// A long run of mixed letters and digits, outside a link.
    private static func random(_ s: String) -> Bool {
        let bare = s.replacing(/https?:\/\/\S+/, with: " ")
        for m in bare.matches(of: /[A-Za-z0-9+\/_=]{32,}/) {
            let w = m.output
            if w.contains(where: \.isUppercase), w.contains(where: \.isLowercase), w.filter(\.isNumber).count >= 3 { return true }
        }
        return false
    }
}
