# Parfit Android

[Android 更新清单](version.json)在首次正式发布后生成。清单指向下载仓中对应版本的签名 APK。Android 发布使用 `android-vX.Y.Z` 标签，桌面依旧使用仓库的 Latest Release 链接。

## 发布

1. 在私有 `AIM-os/parfit-mobile` 仓库的 `main` 运行 **Android Release**，用现有发布签名生成 APK 和清单。记下成功运行的数字 ID。
2. 在本仓库 `main` 运行 **Android Release**，填入该 ID。工作流核对来源、包名、版本号、发布证书和 SHA-256，依次发布带版本的 APK 与清单，再更新本目录的稳定清单。
3. 部分完成时，用同一个移动构建 ID 重跑。公开的 Release 资源以原字节保留。新版本的 versionCode 必须大于所有已经公开的 Android Release，即使上次的稳定清单还没写入。

本仓库的 Actions secret `PARFIT_MOBILE_ACTIONS_READ_TOKEN` 需要对私有移动仓的 Actions 读取权限。签名密钥仍由移动仓构建使用。

现有使用专用下载服务的 Android 0.1.2 必须先安装一次用原密钥签名的迁移版本。若要让旧版应用内收到它，将首次正式构建的同一 APK 和清单追加到原私有发布渠道一次，或由使用者从下载仓手动覆盖安装。之后的应用内更新直接使用本仓的清单。
