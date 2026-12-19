# AES50 完整备份

解压或检出完整标签后，在仓库根目录运行下列命令还原歌曲并检查全部本地构建文件。校验通过后按 README.md 上板。

```bash
cat build/full/song.pcm.part* > build/full/song.pcm
sha256sum -c BACKUP.sha256
```
