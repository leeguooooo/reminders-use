# reminders-use

[English](README.md) · [中文](README.zh-CN.md) · 日本語 · [Español](README.es.md)

Apple リマインダーをコマンドラインから使うツールです。人にも AI エージェントにも使えます。[*-use ファミリー](https://github.com/leeguooooo/plugins)の一つです。

```bash
reminders-use add "Reply to Kim: book the venue" --due 2026-03-13 --key mail:42
reminders-use today
reminders-use done r7kmbktw
reminders-use rm r7kmbktw                   # 30 日間は復元可能
reminders-use changes --since 12 --json     # 完了・変更・削除されたもの
reminders-use --help
```

## インストール

```sh
curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
reminders-use authorize
```

macOS 14 以降が必要です。確認画面は reminders-use の名前で一度だけ出ます。許可すれば、ターミナル、launchd、ほかのアプリのどこから呼んでも有効で、更新後もそのままです。フルディスクアクセス、管理者パスワード、非公開 API は使いません。

## 触れる範囲

- **自分で作ったリストだけ。** 既存のリストを使わせるには `reminders-use lists open リスト名` を実行します。アプリが確認画面を出します。取り消しは `lists close リスト名` です。ほかのリストは名前も出力しません。
- **あなたが決めたことは変えません。** 同じ `--key` で `add` すると、前に書いたものを更新します。それをあなたが変更、完了、削除していれば、そのままにします。
- **`rm` は 30 日間、この Mac に控えを残します。** 場所の通知、タグ、サブタスク、セクション、添付ファイルは公開 API で取得できないため、控えに含まれません。
- **`changes` が削除を伝えるのは 1 分後です。** リストごと消えた場合は 10 分後です。同期中の可能性があるためです。

## プライバシー

リマインダーは iCloud でほかのデバイスに同期され、ロック画面に出ることもあります。確認コード、パスワード、鍵のような文字を含むタイトルやメモは書き込みません。ただし、すべてを防げる保証はありません。

権限は reminders-use のものなので、あなたのユーザーで動くプログラムなら、上記のリストの範囲で利用できます。Mac 上のマルウェアを防ぐものではありません。

書き込みの記録は `~/Library/Group Containers/6ZPXG4KVVS.com.leeguooooo.reminders-use/` にあります。macOS 15 以降では、ほかのプログラムがこのフォルダに入ろうとするとシステムが確認します。フルディスクアクセスを持つプログラムは制限されません。記録を読むことも、書き換えてほかのリストへのアクセスを自分に許すこともできます。外部には何も送りません。GitHub に接続するのは `upgrade` だけです。

## プログラムから使う

すべてのコマンドに `--json` があります。`add` は `created`、`updated`、`unchanged`、または理由付きの `kept` を返します。`edit`、`done`、`undo`、`rm` に `--if-untouched` を付けると、ユーザーが変更したものを飛ばします。終了コード：1 システム、2 コマンドか日付の誤り、3 権限なし、4 見つからない、5 拒否。

コマンドは、あなたのユーザーだけが開けるソケットで、ウインドウのない小さなアプリに依頼を渡します。アプリは必要なときに macOS が起動し、1 分間使われなければ終了します。

## アンインストール

```sh
reminders-use quit
rm -rf ~/.local/bin/reminders-use ~/Library/Application\ Support/reminders-use
```

リマインダーは残ります。

## 参考にしたもの

独立したアプリが権限を持つという考え方は [RemCTL](https://github.com/viticci/remctl) から得ました。はるかに多機能で、フルディスクアクセスが必要です。[rem](https://github.com/BRO3886/rem) と [remindctl](https://github.com/openclaw/remindctl) もあります。いずれのコードも使っていません。

MIT
