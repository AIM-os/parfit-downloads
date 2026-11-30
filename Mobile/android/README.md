# Parfit Android

[Android 更新清单](version.json)在首次正式发布后生成。清单指向下载仓中对应版本的签名 APK。Android 发布使用 `android-vX.Y.Z` 标签，桌面依旧使用仓库的 Latest Release 链接。

## 发布

工作流使用 Actions secret `PARFIT_MOBILE_ACTIONS_READ_TOKEN` 读取私有移动仓的构建产物。签名密钥由移动仓保管。

1. 在 `AIM-os/parfit-mobile` 的 `main` 手动运行 **Android Release**，明确填写 `version_name`，例如 `0.1.6`。记下成功运行并生成 `parfit-android-<版本>` 产物的数字 ID。
2. 在本仓库 `main` 运行 **Android Release**，填入该手动构建 ID。工作流核对来源，并调用 `Mobile/android/publish.sh` 验证正式签名、包名、版本号和 SHA-256，再发布 APK 与清单。
3. 部分完成时，用同一个移动构建 ID 重跑。公开的 Release 资源以原字节保留。新版本的 versionCode 必须大于所有已经公开的 Android Release，即使上次的稳定清单还没写入。

首次发布若尚未配置跨仓读取凭据，可以从移动仓已成功的 `main` 自动发布任务取同一份签名产物。先核对任务的提交 SHA、工作流和版本，用有权限的 `gh` 下载对应产物，再从本仓库执行同一个发布脚本。以下命令使用已确认的 `run_id`、`version` 和指向 Android SDK 的 `ANDROID_HOME`。

```sh
artifact=$(mktemp -d)
gh run download "$run_id" -R AIM-os/parfit-mobile --name "parfit-android-$version" --dir "$artifact"
GH_REPO=AIM-os/parfit-downloads bash Mobile/android/publish.sh "$artifact"
```

现有使用专用下载服务的 Android 0.1.2 必须先安装一次用原密钥签名的迁移版本。若要让旧版应用内收到它，将首次正式构建的同一 APK 和清单追加到原私有发布渠道一次，或由使用者从下载仓手动覆盖安装。之后的应用内更新直接使用本仓的清单。
