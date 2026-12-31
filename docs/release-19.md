# 0.4.0+19 发布说明

代码已合并进两个仓库的 `dev`。还没有部署，没有上传商店，也没有碰过手机。

## 改了什么

- **语音删错东西**：说“删掉 o1 和 o2”，以前会把 o3 删掉。现在一个名字在整段对话里只指一样东西，删掉后不再使用；东西不在了就报错，什么也不改。
- **残缺的指令不执行**：参数不对或被截断时，整个回答都不执行，错误会告诉模型。两家模型和小模型都一样。
- **先同意，再录音**：点“同意”之前，不录音也不发送。
- **独立审查找到 11 个问题，都已修**，主要有：
  - 模型思考时换了设计或楼层，指令会改到新打开的那个；
  - 按“停止”后，留下的确认框还能改图；
  - 一层有两个楼梯时，不问就删第一个；
  - 用户说“不”以后，大模型又问一遍；
  - “最大的卧室”按外框算，L 形房间会选错。
- **语音助手更准、更谨慎**（`ai/accuracy-2`，见 [ai/结果.md](ai/结果.md)）：价格、付款和花费不能用语音改；还没证明有用的新做法默认关闭，不要设置 `GATEWAY_TRY`。
- 0.4.0+18 之后已在 `dev` 里的改动（价格页、施工方报价、备份修复等）也一起发布。商店文案草稿：[release-notes-0.4.0+19.md](release-notes-0.4.0+19.md)。

## 测试结果

- App `scripts/check.sh`：通过。2854 个测试通过，26 个按设置跳过，静态检查没有问题。
- 后端 `scripts/check.sh`：通过，数据库测试连的是本机的临时 MongoDB。
- 第一轮 App 检查有一处失败（一个文件超过 1500 行），改好后全部重跑。合并语音助手的改动后，又全部重跑一遍。检查之后只改了文档。

## 没有验证的

- 真手机上的麦克风、语音和画面。
- 真的大模型和小模型。小模型现在会把更多句子交给大模型，费用会多一些。第 2 步部署网关时会用约 200 句话考一遍，花模型费用。
- 用备份恢复数据库。异地加密备份也还没有建好（`backend/deploy/backup.md`）。
- 哈萨克语和俄语文案，需要母语者看。
- 旧版 App（+18 及以前）不更新，仍会删错东西。

## 命令，按顺序

先在每个终端里运行：

```bash
S=ubuntu@46.247.41.216; Y=~/Desktop/eq/yusal
```

**1. 备份数据库**：要看到刚生成、大小不是 0 的文件，才继续。

```bash
ssh $S 'sudo systemctl start yusal-backup.service && sudo ls -lht /var/backups/yusal | head -3'
```

回退：不需要。这一步只多一份文件。

**2. 部署后端**：先 API，再网关。考试不通过时，网关不会换。

```bash
cd $Y/backend && git switch dev && git pull --ff-only
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o /tmp/yusal-api ./cmd/api
scp /tmp/yusal-api $S:/tmp/yusal-api
ssh $S 'sudo cp -p /opt/yusal/yusal-api /opt/yusal/yusal-api.prev && sudo install -m 0755 -o root -g root /tmp/yusal-api /opt/yusal/yusal-api && sudo systemctl restart yusal-api'
scripts/deploy-gateway.sh $S
```

回退（哪个有问题就退哪个）：

```bash
ssh $S 'sudo cp -p /opt/yusal/yusal-api.prev /opt/yusal/yusal-api && sudo systemctl restart yusal-api'
ssh $S 'sudo cp -p /opt/yusal/yusal-gateway.prev /opt/yusal/yusal-gateway && sudo systemctl restart yusal-gateway'
```

**3. 检查后端**：再用手机上现在的 +18 登录、打开设计、说一句话。有问题就用第 2 步的回退。

```bash
ssh $S 'curl -fsS 127.0.0.1:8081/health; curl -fsS 127.0.0.1:8081/db-health; curl -fsS 127.0.0.1:8092/healthz; systemctl is-active yusal-api yusal-gateway'
curl -fsS https://yusal.46-247-41-216.sslip.io/health
```

**4. 打包**：必须在 `yusal_app` 里做，签名文件只在那里。

```bash
cd $Y/yusal_app && git switch dev && git pull --ff-only && grep ^version pubspec.yaml   # 0.4.0+19
flutter build appbundle --release && cp build/app/outputs/bundle/release/app-release.aab $Y/release/uisal-0.4.0+19.aab
flutter build ipa --release && cp build/ios/ipa/*.ipa $Y/release/uisal-0.4.0+19.ipa
flutter build apk --release && cp build/app/outputs/flutter-apk/app-release.apk $Y/release/uisal-0.4.0+19.apk
```

回退：删掉这三个文件。

**5. 在备用手机上试**：只插备用机，列表里只能有它。不要用 `scripts/install_dev.sh`：它和正式 App 是同一个包名，在 iPhone 上可能先删掉旧 App 和数据。

```bash
adb devices
adb -d install -r $Y/release/uisal-0.4.0+19.apk
```

iPhone：用 Transporter 上传 `.ipa`，在备用机的 TestFlight 里安装。

试这几样：第一次点语音，先不同意，再同意；说“删掉这两扇窗”，然后撤销；模型思考时换楼层；按“停止”；打开价格页；备份一次。

回退：不发布，把问题记下来。备用机装不上时不要卸载正式 App。

**6. 发布**：

- Android：Play Console 上传 `.aab`，先发 20%，看一天崩溃率，再发 100%。
- iPhone：App Store Connect 选 +19 提交审核，打开“分阶段发布”。

回退：在商店里暂停发布。已经更新的手机退不回去，要修好后发 +20。后端不用跟着退。
