# 康复视频资源

0.1.75 发布版中，「康复视频」按服务器清单顺序显示医院提供的课程。中英文界面共用视频，标题按界面语言切换，讲解语种取自清单。

[线上课程清单](https://ccqspace.site/pd-rehab/assets/dance/v2/resources-v2.json) 采用 HTTPS GET，使用 ETag 重验证。[hospital_catalogue.json](hospital_catalogue.json) 是首次离线进入时使用的小型随包清单。App 校验目录后注册到 Android 缓存。最后一份有效目录保存在本机，刷新失败时继续可用。

播放器仅按需读取当前选中分段；没有整段下载按钮、后台下载任务或其他分段预取。缓存位于 Android 私有 noBackup 目录，上限 1 GiB，保留 LRU、活动文件保护及可用空间预算。完整本地字节通过 SHA-256 校验后才报告可离线播放；部分缓存仍可能需要联网。网络和缓存失败可重试，未产生有效播放时不计入训练时长。

[remote_manifest.json](remote_manifest.json) 保存三门旧课程的兼容视频元数据。历史记录继续使用原标题、课程 ID 和完成量，支持原有课程再次练习。[manifest.json](manifest.json) 和恢复脚本用于旧资源归档。APK 只包含清单，视频从服务器按需读取。
