# reminders-use

[English](README.md) · 中文 · [日本語](README.ja.md) · [Español](README.es.md)

在命令行里用苹果提醒事项，人和 AI 都能用。属于 [*-use 家族](https://github.com/leeguooooo/plugins)。

```bash
reminders-use add "Reply to Kim: book the venue" --due 2026-03-13 --key mail:42
reminders-use today
reminders-use done r7kmbktw
reminders-use rm r7kmbktw                   # 30 天内能还原
reminders-use changes --since 12 --json     # 你勾掉、改期、删掉了哪些
reminders-use --help
```

## 安装

```sh
curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
reminders-use authorize
```

需要 macOS 14 或更新。系统只问一次，弹窗里写的是 reminders-use；同意后，终端、launchd 任务、别的 App 来调用都算数，升级也不用再点。不要完全磁盘访问，不要管理员密码，不用私有接口。

## 它会动什么

- **只动自己建的列表。** 要让它读写你的某个列表，运行 `reminders-use lists open 列表名`，它的 App 会弹窗问你；`lists close 列表名` 收回。你的其它列表，它连名字都不会说出去。
- **你决定过的不再动。** 带同一个 `--key` 再 `add`，改的是原来那条。那条你改过、勾掉或删掉了，就保持你留下的样子。
- **`rm` 会在这台 Mac 上留 30 天备份。** 位置提醒、标签、子任务、分区和附件不在备份里，苹果的公开接口拿不到。
- **`changes` 报删除会晚一分钟**，整个列表不见时晚十分钟，因为也可能只是还没同步完。

## 隐私

提醒事项会经 iCloud 同步到你的其它设备，也可能显示在锁屏上。标题和备注里像有验证码、密码或密钥的，一律不写。这只是过滤，不能保证全拦住。

提醒事项的权限归 reminders-use，所以以你的身份运行的程序都能用它，范围是上面说的那些列表。它挡不住你 Mac 上的恶意软件。

写过什么记在 `~/Library/Group Containers/6ZPXG4KVVS.com.leeguooooo.reminders-use/`。macOS 15 起，别的程序要进这个目录，系统会先问你。有完全磁盘访问权限的程序不受限：它能读这份记录，也能改它，给自己放行你的其它列表。内容不会发到任何地方，只有 `upgrade` 会连 GitHub。

## 给程序用

所有命令都有 `--json`。`add` 返回 `created`、`updated`、`unchanged`，或 `kept` 加原因。`edit`、`done`、`undo`、`rm` 带上 `--if-untouched`，就会跳过用户改过的。退出码：1 系统错误，2 命令或日期不对，3 没有授权，4 找不到，5 拒绝。

命令通过只有你这个用户能打开的 socket，把请求交给一个没有窗口的小 App。系统在需要时启动它，闲一分钟就退出。

## 卸载

```sh
reminders-use quit
rm -rf ~/.local/bin/reminders-use ~/Library/Application\ Support/reminders-use
```

提醒都会留着。

## 参考过的项目

由独立 App 持有权限，这个思路来自 [RemCTL](https://github.com/viticci/remctl)；它的功能多得多，需要完全磁盘访问。另见 [rem](https://github.com/BRO3886/rem) 和 [remindctl](https://github.com/openclaw/remindctl)。没有使用它们的代码。

MIT
