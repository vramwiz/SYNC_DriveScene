# 走行演出の配布 ZIP

`make_release_zip.bat` は `SYNC_DriveScene.auf2` を `SYNC_DriveScene.zip` にまとめ、`SYNC_DriveScene.catalog.json` の末尾バージョンに本体の XXH3-128 を記録します。

- AUF2 の標準参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_DriveScene` です。
- AUF2 の製品バージョンとカタログの末尾バージョンを合わせます。カタログの `release_date` には公開日を記載します。
- `xxhsum.exe` は [xxHash 公式の Windows 版](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4) を `Win64\Dependencies\xxHash-0.8.4` に置くか、PATH に登録します。

```bat
setup\make_release_zip.bat
setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_DriveScene" -XxhsumPath "D:\Tools\xxhsum.exe"
```

ZIP 内の `SYNC_DriveScene` フォルダーには AUF2、README、景観の見本画像、ライセンス全文、著作権と共通基盤の由来を収録します。プラグインマネージャーのアンインストールはこの製品専用フォルダーを対象にします。

GitHub リリースにはタグと同じバージョンの ZIP とカタログ JSON を添付します。
