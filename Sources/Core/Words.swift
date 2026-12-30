import Foundation

public enum Lang: Int, Sendable {
    case en, zh, ja, es
    public static func pick(_ wanted: String?, _ preferred: [String]) -> Lang {
        for s in [wanted].compactMap({ $0 }) + preferred {
            switch s.lowercased().prefix(2) {
            case "en": return .en
            case "zh": return .zh
            case "ja": return .ja
            case "es": return .es
            default: continue
            }
        }
        return .en
    }
    func of(_ t: [String]) -> String { t[rawValue] }
}

public enum Words {
    public static func problem(_ p: Reply.Problem, _ l: Lang) -> String {
        let d = p.detail
        func withDetail(_ s: String) -> String { d.isEmpty ? s : s + (l == .en || l == .es ? ": " : "：") + d }
        switch p.code {
        case .usage: return withDetail(l.of(["Not a valid command or option (see reminders-use --help)", "命令或选项不对（见 reminders-use --help）", "コマンドまたはオプションが正しくありません（reminders-use --help を参照）", "Orden u opción no válida (consulta reminders-use --help)"]))
        case .badDate: return withDetail(l.of(["Cannot read this date. Use 2026-01-02, 2026-01-02T15:00, today, tomorrow or +3d", "看不懂这个日期。可用 2026-01-02、2026-01-02T15:00、today、tomorrow、+3d", "日付を読み取れません。2026-01-02、2026-01-02T15:00、today、tomorrow、+3d が使えます", "No se entiende la fecha. Usa 2026-01-02, 2026-01-02T15:00, today, tomorrow o +3d"]))
        case .secret: return l.of(["Refused: the text looks like it holds a code, password or key. Reminders sync through iCloud", "没有写入：文字里像是有验证码、密码或密钥。提醒事项会经 iCloud 同步", "書き込みませんでした。確認コード、パスワード、鍵のような文字が含まれています。リマインダーは iCloud で同期されます", "No se ha escrito: el texto parece contener un código, una contraseña o una clave. Los recordatorios se sincronizan por iCloud"])
        case .notFound: return withDetail(l.of(["No such reminder", "找不到这条提醒", "リマインダーが見つかりません", "No existe ese recordatorio"]))
        case .notAuthorized: return l.of(["reminders-use may not use Reminders yet. Run: reminders-use authorize", "reminders-use 还没有提醒事项的权限。请运行：reminders-use authorize", "reminders-use にリマインダーの権限がありません。実行してください：reminders-use authorize", "reminders-use aún no tiene permiso para Recordatorios. Ejecuta: reminders-use authorize"])
        case .listNotOwned: return withDetail(l.of(["This list is yours, not one reminders-use made. To let it in, run: reminders-use lists open NAME", "这个列表不是 reminders-use 建的。要让它读写，请运行：reminders-use lists open 列表名", "このリストは reminders-use が作ったものではありません。許可するには：reminders-use lists open リスト名", "Esta lista no la creó reminders-use. Para darle acceso: reminders-use lists open NOMBRE"]))
        case .listMissing: return withDetail(l.of(["No such list, or it was deleted", "没有这个列表，或已被删掉", "リストがないか、削除されています", "La lista no existe o se ha eliminado"]))
        case .listRefused: return withDetail(l.of(["You did not allow this list", "你没有同意打开这个列表", "このリストは許可されませんでした", "No has permitido el acceso a esta lista"]))
        case .listNotEmpty: return withDetail(l.of(["The list also holds reminders you added yourself, so it was left alone", "列表里有你自己加的提醒，没有删", "自分で追加したリマインダーがあるため、削除しませんでした", "La lista contiene recordatorios tuyos; no se ha eliminado"]))
        case .readOnly: return withDetail(l.of(["This list cannot be changed", "这个列表不能修改", "このリストは変更できません", "Esta lista no se puede modificar"]))
        case .notInTrash: return l.of(["Not in the trash", "回收里没有这条", "ゴミ箱にありません", "No está en la papelera"])
        case .hostDown: return withDetail(l.of(["The reminders-use app did not start. Are you logged in to the desktop?", "reminders-use 的 App 没能启动。这台 Mac 登录桌面了吗？", "reminders-use アプリを起動できません。デスクトップにログインしていますか？", "La app reminders-use no se ha iniciado. ¿Has iniciado sesión en el escritorio?"]))
        case .state: return withDetail(l.of(["The record of what was written cannot be read. Nothing was changed", "写入记录读不出来，什么都没有改", "書き込み記録を読み取れません。何も変更していません", "No se puede leer el registro. No se ha cambiado nada"]))
        case .system: return withDetail(l.of(["Reminders returned an error", "提醒事项报错", "リマインダーのエラー", "Recordatorios devolvió un error"]))
        }
    }

    public static func outcome(_ s: String, _ l: Lang) -> String {
        let t: [String: [String]] = [
            "created": ["Added", "已添加", "追加しました", "Añadido"], "updated": ["Updated", "已更新", "更新しました", "Actualizado"],
            "unchanged": ["No change", "没有变化", "変更なし", "Sin cambios"], "kept": ["Left alone", "没有动", "そのままにしました", "Sin tocar"],
            "completed": ["Done", "已完成", "完了しました", "Hecho"], "reopened": ["Not done", "已改回未完成", "未完了に戻しました", "Pendiente de nuevo"],
            "edited": ["Changed", "已修改", "変更しました", "Modificado"], "trashed": ["In the trash", "已放进回收", "ゴミ箱に入れました", "En la papelera"],
            "claimed": ["Taken over", "已接管", "引き継ぎました", "Asumido"], "restored": ["Restored", "已还原", "復元しました", "Restaurado"], "rescheduled": ["New date", "改期", "日付変更", "Nueva fecha"],
            "moved": ["Moved", "换了列表", "移動", "Movido"], "deleted": ["Deleted", "被删掉", "削除", "Eliminado"], "reappeared": ["Back again", "又出现了", "再び表示", "Ha vuelto"],
            "user_changed": ["you changed it", "你改过", "変更済みのため", "lo has cambiado"], "user_completed": ["you ticked it off", "你已勾掉", "完了済みのため", "lo has completado"],
            "user_deleted": ["you deleted it", "你已删掉", "削除済みのため", "lo has eliminado"],
        ]
        return t[s].map(l.of) ?? s
    }

    public static func status(_ s: StatusView, _ l: Lang) -> String {
        let access: [String: [String]] = [
            "granted": ["Reminders: allowed", "提醒事项：已授权", "リマインダー：許可済み", "Recordatorios: permitido"],
            "not_asked": ["Reminders: not asked yet. Run: reminders-use authorize", "提醒事项：还没问过你。请运行：reminders-use authorize", "リマインダー：未確認。実行してください：reminders-use authorize", "Recordatorios: aún sin preguntar. Ejecuta: reminders-use authorize"],
            "denied": ["Reminders: denied. Turn on reminders-use in System Settings > Privacy & Security > Reminders", "提醒事项：被拒绝。请到 系统设置 > 隐私与安全性 > 提醒事项 打开 reminders-use", "リマインダー：拒否。システム設定 > プライバシーとセキュリティ > リマインダー で reminders-use をオンにしてください", "Recordatorios: denegado. Activa reminders-use en Ajustes del Sistema > Privacidad y seguridad > Recordatorios"],
            "restricted": ["Reminders: blocked by a policy on this Mac", "提醒事项：被这台 Mac 的管理策略禁止", "リマインダー：この Mac のポリシーで禁止されています", "Recordatorios: bloqueado por una política de este Mac"],
        ]
        let lists = l.of(["Lists", "列表", "リスト", "Listas"]) + (l == .en || l == .es ? ": " : "：") + (s.lists.isEmpty ? "-" : s.lists.joined(separator: ", "))
        return "reminders-use " + s.version + "\n" + (access[s.access].map(l.of) ?? s.access) + "\n" + lists
    }

    public static func none(_ l: Lang) -> String { l.of(["Nothing here", "没有", "ありません", "Nada"]) }
    public static func lossy(_ l: Lang) -> String { l.of(["Its place alarm cannot be restored", "它的位置提醒还原不了", "場所の通知は復元できません", "Su aviso por ubicación no se puede restaurar"]) }

    /// The window in which the user opens a list: title, text, yes, no.
    public static func consent(_ list: String, _ l: Lang) -> (String, String, String, String) {
        (l.of(["Let reminders-use into the list “\(list)”?", "让 reminders-use 读写列表「\(list)」吗？", "リスト「\(list)」へのアクセスを許可しますか？", "¿Permitir que reminders-use acceda a la lista «\(list)»?"]),
         l.of(["Programs on this Mac that use reminders-use will be able to read and change everything in it. To take this back: reminders-use lists close", "同意后，这台 Mac 上使用 reminders-use 的程序都能读和改里面的所有提醒。收回：reminders-use lists close", "許可すると、この Mac で reminders-use を使うプログラムが中のすべてのリマインダーを読み書きできます。取り消し：reminders-use lists close", "Los programas de este Mac que usan reminders-use podrán leer y cambiar todo su contenido. Para retirarlo: reminders-use lists close"]),
         l.of(["Allow", "同意", "許可", "Permitir"]), l.of(["Don’t Allow", "不同意", "許可しない", "No permitir"]))
    }

    public static func help(_ l: Lang) -> String {
        func row(_ c: String, _ t: [String]) -> String { "  " + c.padding(toLength: max(34, c.count + 2), withPad: " ", startingAt: 0) + l.of(t) }
        return ([
            l.of(["reminders-use: Apple Reminders from the command line. It writes only to lists it made.", "reminders-use：在命令行里用苹果提醒事项。只写自己建的列表。", "reminders-use：コマンドラインで Apple リマインダーを使います。書き込むのは自分で作ったリストだけです。", "reminders-use: Recordatorios de Apple desde la terminal. Solo escribe en las listas que ha creado."]), "",
            row("status", ["access, version, lists", "授权、版本、列表", "権限、バージョン、リスト", "permiso, versión, listas"]),
            row("authorize", ["ask for access to Reminders", "申请提醒事项权限", "リマインダーの権限を求める", "pedir permiso para Recordatorios"]),
            row("lists", ["lists it may use", "能用的列表", "使えるリスト", "listas disponibles"]),
            row("lists create|rm NAME", ["make a list, or delete one it made", "新建列表，或删掉自己建的", "リストを作成、または作成したリストを削除", "crear una lista o eliminar una propia"]),
            row("lists open|close NAME", ["let it into a list of yours (a window asks you), or out again", "让它读写你的某个列表（会弹窗问你），或收回", "自分のリストを許可（確認画面が出ます）、または取り消し", "dar acceso a una lista tuya (se te pregunta) o retirarlo"]),
            row("add TITLE", ["[--list --due --notes --priority --key]", "[--list --due --notes --priority --key]", "[--list --due --notes --priority --key]", "[--list --due --notes --priority --key]"]),
            row("show [ID...]", ["[--list --done --key]", "[--list --done --key]", "[--list --done --key]", "[--list --done --key]"]),
            row("edit ID", ["[--title --notes --due|--no-due --priority --list]", "[--title --notes --due|--no-due --priority --list]", "[--title --notes --due|--no-due --priority --list]", "[--title --notes --due|--no-due --priority --list]"]),
            row("done | undo ID...", ["tick off, or take that back", "勾掉，或改回未完成", "完了にする、または戻す", "completar o deshacer"]),
            row("rm | restore ID...", ["to the trash for 30 days, or back", "放进回收（留 30 天），或还原", "ゴミ箱へ（30 日間）、または復元", "a la papelera 30 días, o recuperar"]),
            row("trash", ["what can be restored", "能还原的", "復元できるもの", "lo que se puede recuperar"]),
            row("search WORDS | today | overdue", ["[--list --done]", "[--list --done]", "[--list --done]", "[--list --done]"]),
            row("changes [--since N]", ["what you ticked off, moved or deleted [--key-prefix]", "你勾掉、改期、删掉了哪些 [--key-prefix]", "完了・変更・削除されたもの [--key-prefix]", "lo que has completado, cambiado o eliminado [--key-prefix]"]),
            row("claim [ID] --key K --title T", ["take over what another program wrote [--due]", "接管别的程序写的提醒 [--due]", "ほかのプログラムが書いたものを引き継ぐ [--due]", "asumir lo que escribió otro programa [--due]"]),
            row("upgrade [--check]", ["install the newest version", "升级到最新版", "最新版に更新", "instalar la última versión"]),
            row("skill install", ["the instructions for AI agents", "安装给 AI 用的说明", "AI エージェント用の説明を入れる", "instrucciones para agentes de IA"]),
            "",
            row("--json", ["machine-readable output, for every command", "输出 JSON，所有命令都能用", "JSON で出力（全コマンド）", "salida JSON, en todas las órdenes"]),
            row("--key K", ["name of the source: the same key never adds twice", "来源编号：同一个编号不会重复建", "元の識別子：同じ値で二重に追加しません", "identificador de origen: nunca se añade dos veces"]),
            row("--if-untouched", ["skip what you changed yourself (edit, done, undo, rm)", "你自己改过的就跳过（edit、done、undo、rm）", "自分で変更したものは飛ばす（edit、done、undo、rm）", "omitir lo que has cambiado tú (edit, done, undo, rm)"]),
            row("--due", ["2026-01-02, 2026-01-02T15:00, today, tomorrow, +3d", "2026-01-02、2026-01-02T15:00、today、tomorrow、+3d", "2026-01-02、2026-01-02T15:00、today、tomorrow、+3d", "2026-01-02, 2026-01-02T15:00, today, tomorrow, +3d"]),
            row("--notes -", ["read the notes from standard input", "从标准输入读备注", "メモを標準入力から読む", "leer las notas de la entrada estándar"]),
            row("--priority", ["none, low, medium, high", "none、low、medium、high", "none、low、medium、high", "none, low, medium, high"]),
            row("--lang", ["en, zh, ja, es", "en、zh、ja、es", "en、zh、ja、es", "en, zh, ja, es"]),
        ] as [String]).joined(separator: "\n")
    }
}

public func render(_ r: Reply, _ l: Lang) -> String {
    if let p = r.error { return Words.problem(p, l) }
    if let s = r.status { return Words.status(s, l) }
    func line(_ v: ReminderView) -> String {
        [v.id, v.completed ? "[x]" : "[ ]", v.title, v.due.map { ($0.count == 10 ? $0 : String($0.prefix(16)).replacingOccurrences(of: "T", with: " ")) + (v.overdue ? " !" : "") }, v.list.isEmpty ? nil : "(" + v.list + ")"].compactMap { $0 }.joined(separator: "  ")
    }
    if let rs = r.results {
        return rs.map { x in
            var s = Words.outcome(x.outcome, l)
            if let y = x.reason { s += " (" + Words.outcome(y, l) + ")" }
            if let v = x.reminder { s += "  " + line(v) }
            return x.lossy == true ? s + "\n" + Words.lossy(l) : s
        }.joined(separator: "\n")
    }
    if let v = r.reminders { return v.isEmpty ? Words.none(l) : v.map(line).joined(separator: "\n") }
    if let v = r.lists { return v.isEmpty ? Words.none(l) : v.map(\.title).joined(separator: "\n") }
    if let v = r.changes {
        let rows = v.map { c in [c.id, Words.outcome(c.change, l), c.title, c.from == nil && c.to == nil ? nil : (c.from ?? "-") + " -> " + (c.to ?? "-")].compactMap { $0 }.joined(separator: "  ") }
        return (rows.isEmpty ? [Words.none(l)] : rows).joined(separator: "\n") + "\n--since " + String(r.cursor ?? 0)
    }
    return "ok"
}
