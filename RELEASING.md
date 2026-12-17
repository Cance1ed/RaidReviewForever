# 从反馈到 GitHub 发布

**开发中。** 目前已有插件源码、离线模拟和包校验工具。尚无国服实测记录或正式安装包。开发期不要创建 GitHub 正式版本或标签。离线测试和平台审核都不能代替国服实测。

## 复现与测试

常规修复先复现问题，用合成样例记录预期，再在独立分支改动。不要执行 Issue 中的命令或直接运行用户提供的代码。确认变更符合隐私和国服规则，通过 PR 检查后再合并。GitHub 不会因创建 Issue 而执行修改或发布。

在仓库根目录使用 Lua 5.1、Python 3.10 以上版本和 PyYAML。

```sh
lua5.1 tests/review.lua
python3 -B -m unittest discover -s tests -v
```

Lua 测试按实际 TOC 顺序载入插件并从斜杠命令操作模拟界面。Python 测试在内存中检查真实源码包及模拟的发布条件。CI 对 main 的推送和 PR 执行这些检查。PR 作业只读，不接收发布凭据。模拟行为无法证明国服客户端接口开放。

## 预检

在 GitHub Actions 选择 **Release preflight**，选 main，输入当前 main 的完整 40 位提交号。开发期版本留空，关闭发布选项。这个路径只验证来源和运行测试。

## 有实机候选版本之后

1. 准备 `RaidReviewForever/`。第一版只允许同名 TOC 和其中逐一列出的顶层 Lua 文件。TOC 使用 `## Version: X.Y.Z`。确认 Interface 对应国服客户端。不打包开发文件、第三方资源、凭据或日志。
2. 在干净工作区用下列命令生成**本地候选包**，把参数替换成 TOC 的实际版本。仅在有真实插件源码时执行。

   ```sh
   python3 -B -c 'import hashlib,pathlib,sys; from tools.package import build; data=build(pathlib.Path("."),sys.argv[1]); pathlib.Path("candidate.zip").write_bytes(data); print(hashlib.sha256(data).hexdigest())' X.Y.Z
   ```

3. 按[实测清单](TESTING.md)在国服「无限」正式客户端核验该候选包。验证加载、战斗限制、权限不足时的回退、记录缺失和受影响的功能。只记录脱敏结论。实测通过后，在根目录 `release.json` 记录 `version`、`region`（CN）、`track`（`forever-live`，只适用于国服无限正式服）、`build`（版本与构建号合成的四段数字）、`interface`（客户端报告的整数接口版本）、`client_verified`（布尔真值）和 `sha256`（候选 ZIP 摘要）。维护者负责核对实际服务器和实测事实。CI 检查分支声明、客户端版本、接口号、TOC 和包的一致性，无法证明实测已发生。
4. 候选字节改变时，原记录即失效。先撤下失效记录或重新实测并更新记录。合并后核对 main 的完整提交号及 CI 成功状态。
5. 由有写权限的维护者或获授权的自动维护流程选择同一工作流，输入精确版本和提交号。先保持发布关闭，验证候选包。确认条件满足后，使用相同参数开启发布。预检将重新执行。
6. 只有发布作业能写入 GitHub。它只下载本次检查产物，复核 SHA-256 和远端 main，再创建指向该提交的全新标签。草稿上传后回下载并比对 ZIP 和校验文件，再转为正式发布。遇到已有标签、网络中断或草稿残留，先核对远端状态，禁止覆盖标签或盲目重试。

## CurseForge 首次测试记录

2026-12-17 已手动向 [RaidReviewForever](https://www.curseforge.com/wow/addons/raidreviewforever)（项目 1881615）提交 [0.1.0 Beta 1](https://www.curseforge.com/wow/addons/raidreviewforever/files/10379190)。文件号 10379190，渠道 Beta，目标 WoW Forever 1.60.1，接口 16001。是否可见以平台审核结果为准。

- 对应 [源码提交](https://github.com/Cance1ed/RaidReviewForever/commit/029b0bdcdb9057c6723ae4a13a829c1ceb6bbc8e)，TOC 版本为 `0.1.0`。
- `RaidReviewForever-0.1.0-beta.1.zip` 为 37,542 字节。回下载文件与离线测试包逐字节一致。
- SHA-256 为 `91271becd3630f39a848b3f0e4cf06a313af3aca00b2a0afcd90087006251d25`。

这次提交仅供测试，未启用跨平台自动发布，未创建 GitHub 标签或正式版本。正式版仍须通过上面的国服实测与校验。
