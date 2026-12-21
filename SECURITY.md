# 隐私和安全 · Privacy and security

## 哪些信息请留在本机

- 原片、照片、视频、音频、缩略图、截图、成片和伴随文件可能含人脸、声音、定位、拍摄时间和设备信息。校验复制保留原始字节，原片本身不会脱敏。
- 影像库、索引、交接单、剪辑工程、CSV、测试快照、错误日志和 Skill 工作目录可能含文件路径、资源标识、镜头内容、选择记录和私人备注。即使只有哈希值也可能关联同一份素材。
- 不要把库或剪辑输出放进仓库。报告问题时使用合成数据，删去路径、卷名、用户名、设备标识、交接编号和凭据。`Scripts/doctor.py` 只检查工具能力，适合协助排查依赖问题。

## 使用边界

应用通过系统照片权限访问 PhotoKit，按选定日期读取授权内容。云端原件可能由 iCloud 下载。启用本次运行的相机自动归档会扩大到所有日期，仅在确实需要时使用。请只处理可信来源，使用受支持且已更新的 macOS、FFmpeg 和 Python 环境。

本机处理不会自动把项目推送到代码托管平台。调用外部助手、在云盘同步工作目录或另行分享文件，会引入各自的数据传输机制。使用前请核对权限。交接编号用来在本地定位范围，不能替代系统账号隔离或磁盘保护。

## 反馈

有安全影响的问题，请优先使用仓库启用的私密漏洞报告渠道。若没有可用的私密渠道，可先公开询问如何私下联系维护者，避免附带可利用的细节。不要公开上传真实图库、原始日志、访问令牌或私人画面。

Keep the entire library, project folders, exports and receipts private. Verified copies preserve the original metadata. PhotoKit can download cloud originals. External assistants and synced folders have separate data policies. Use synthetic fixtures and redact logs. Report vulnerabilities privately when a private channel is available. Otherwise ask for a private contact without disclosing sensitive details.
