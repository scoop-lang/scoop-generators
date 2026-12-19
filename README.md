# scoop-generators

用 Scoop 实现的 generator 协议 v2 客户端和三个可独立运行的宿主程序。工作区使用 Scoop 0.1.1 验证。

| 包坐标 | 安装后的 `@GenerateWith` 名称 | 负责的工作 |
| --- | --- | --- |
| [scoop:scoop.generator](generator/) | 库依赖 | 处理标准输入输出、语义查询、诊断和源码生成 |
| [scoop:scoop-codec-generator](codec/) | `scoop.generator.codec` | 生成 `ValueEncoder.encode` 和 `ValueDecoder.decode` |
| [scoop:scoop-cli-generator](cli/) | `scoop.generator.cli` | 生成 `CliArguments.entries` 和 `CliArguments.bind` |
| [scoop:scoop-db-generator](db/) | `scoop.generator.db` | 生成 `RowWriter.writeRow` 和 `RowReader.readRow` |

## 安装和使用

包发布到注册表后，可按需安装。Windows 官方安装程序提供的命令是 `sco`。

```sh
scoop install scoop:scoop-codec-generator
scoop install scoop:scoop-cli-generator
scoop install scoop:scoop-db-generator
scoop install --list
```

也可以在仓库根目录直接安装当前源码。

```sh
scoop install --path codec
scoop install --path cli
scoop install --path db
```

三个程序通过 `[tool.install]` 安装到 `$SCOOP_HOME/generators`，默认位于 `~/.scoop/generators`。在 `@GenerateWith` 中使用表中的名称，编译器会自动查找对应的程序。[示例](examples/installed.scoop) 解析位置参数，将它写入数据库行并读回，再输出 JSON。

```sh
scoop run examples/installed.scoop --release -- sample.txt
# {"file":"sample.txt"}
```

## 沿用内置生成器的注解

工具链保留了 `scoop.codec`、`scoop.cli` 和 `scoop.db`。已有项目可以用 `--generator` 将这些名字绑定到安装目录中的程序，保留原注解。

```sh
bin="${SCOOP_HOME:-$HOME/.scoop}/generators"
scoop test integration --release \
    --generator "scoop.codec=$bin/scoop.generator.codec" \
    --generator "scoop.cli=$bin/scoop.generator.cli" \
    --generator "scoop.db=$bin/scoop.generator.db"
```

## 从源码构建

在仓库根目录运行。首次运行需要访问 Scoop 包仓库或使用已有的包缓存。

```sh
mkdir -p target/generators
for name in codec cli db; do
    scoop build "$name" --release -o "$PWD/target/generators/scoop-$name-generator"
done
```

[集成测试](integration/tests/options.scoop) 显式使用本次构建的程序，验证同一个 [companion](integration/src/options.scoop) 生成的命令行、JSON 和数据库转换。

```sh
bin="$PWD/target/generators"
scoop test integration --release \
    --generator "scoop.codec=$bin/scoop-codec-generator" \
    --generator "scoop.cli=$bin/scoop-cli-generator" \
    --generator "scoop.db=$bin/scoop-db-generator"
```

`scoop check` 和 `scoop build` 也支持这些选项。可以只指定需要替换的一个生成器。交叉编译应用时，先按宿主机平台构建生成器。

## 用客户端写一个生成器

假定 `scoop-generators`、`name-generator` 和 `app` 在同一个父目录。新建 group 为 `demo` 的 executable Cone `name-generator`，在它的 `Cone.toml` 中加入以下依赖。

```toml
[dependencies]
"scoop:scoop.core" = "0.1.0"
"scoop:scoop.generator" = { path = "../scoop-generators/generator", version = "0.1.1" }
```

将生成器入口放入 `name-generator/src/main.scoop`。它先核对接口的导出身份，再向编译器查询实际类型的名称。

```scoop
package demo

import scoop.generator.*
import scoop.generator.source.literal

fun main() {
    runGenerator("demo.name") { ctx ->
        if (ctx.method.name != "typeName") return@runGenerator None
        val req = ctx.unaryRequirement(["demo", "HasName"]) ?: return@runGenerator None
        val name = ctx.describe(req.target).text("name")
        Some("{ return " + literal(name) + " }")
    }
}
```

应用 `app` 也使用 group 为 `demo` 的 executable Cone。将下列代码放入 `app/src/main.scoop`，包名会参与接口查找。

```scoop
package demo

public interface HasName<T> {
    public fun typeName(): String
}

@GenerateWith("demo.name", ["HasName<Int>"])
object Demo : HasName<Int>

fun main() {
    println(Demo.typeName())
}
```

在共同的父目录运行下列命令，应用会输出 `Int`。

```sh
scoop build name-generator --release -o "$PWD/demo-name"
scoop run app --release --generator "demo.name=$PWD/demo-name"
```

每次回调处理一个待填方法。`Some(source)` 返回带花括号的方法体，`None` 跳过该方法。抛出 `GenerationError` 可报告带位置和附注的错误，`ctx.report` 可发出警告。标准输出只承载协议帧。

[GeneratorContext](generator/src/queries.scoop) 提供协议的八类查询。`describe` 和 `membersOf` 在当前方法内复用查询结果。类型、方法和声明引用保留协议身份，详细的成员、注解与正文数据使用 `JsonValue`。若直接调用 JSON 库 API，可在自己的 Cone 中声明 `scoop:scoop.json` 依赖。更多细节见[设计说明](DESIGN.md)。

## 验证

```sh
./test.sh
```

脚本检查格式和类型，执行协议与源码生成单元测试，构建三个宿主程序，再显式绑定它们运行集成测试和编译失败用例。已有离线缓存时可用 `./test.sh --offline`，也可以传入 `--package-cache <目录>`。

需要与内置实现比对时，可对同一消费项目分别执行带和不带 `--generator` 的 `scoop build <项目> --release --emit-slib --tests --emit generated --dump-dir <目录>`。使用两个不同的输出目录，比较其中的 `generated.scoop`。这些文件仅供检查，不需要加入源码目录。

## CI 与发布

[CI](.github/workflows/ci.yml) 在推送到 `main` 和拉取请求时运行，在 Linux x86-64、Linux ARM64、macOS ARM64 和 Windows x86-64 上执行 `test.sh`。Windows 使用 Git Bash、`sco` 和 MSVC 开发环境。打包作业向临时本地注册表发布四个包，按坐标安装三个生成器，再运行示例验证自动发现。候选包作业还会模拟协议客户端的注册表发布。

[Release](.github/workflows/release.yml) 沿用 Scoop 的单包标签。手工运行仅生成候选包。只有推送与清单版本匹配的标签才会上传到注册表。标签对应的提交已有成功的主分支 CI 时会复用该结果。集成测试 Cone 不发布。

| Cone | 标签示例 |
| --- | --- |
| 协议客户端 | `scoop/scoop.generator/v0.1.1` |
| 编解码 | `scoop/scoop-codec-generator/v0.1.0` |
| 命令行 | `scoop/scoop-cli-generator/v0.1.0` |
| 数据库 | `scoop/scoop-db-generator/v0.1.0` |

请先发布 `scoop:scoop.generator` 0.1.1，再发布三个工具。它们在本地使用路径依赖，打包后通过注册表获取支持多个名称的客户端。正式发布使用仓库 Actions 变量 `R2_BUCKET_NAME`、`R2_ENDPOINT_URL` 和密钥 `R2_ACCESS_KEY_ID`、`R2_SECRET_ACCESS_KEY`。

## 许可

沿用 Scoop 的 [MIT](LICENSE-MIT) 或 [Apache-2.0](LICENSE-APACHE) 双许可。
