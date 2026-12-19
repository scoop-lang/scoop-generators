# Scoop 生成器

本仓库遵守 [Scoop 生成器协议](https://github.com/scoop-lang/scoop/blob/main/docs/generator-protocol/PROTOCOL.md) 的版本 2。编译器选择待填方法并提供语义查询。宿主进程只返回普通 Scoop 方法体和结构化诊断，由编译器处理可见性、绑定、类型检查和代码生成。

## 客户端

`runGenerator` 接受一个名称或一组可用名称。一次请求仍只对应一个名称，未列出的名称返回 JSON-RPC 错误 `-32602`。三个工具分别以 `scoop.generator.codec`、`scoop.generator.cli` 和 `scoop.generator.db` 安装。工具链保留的 `scoop.codec`、`scoop.cli` 和 `scoop.db` 可通过 `--generator` 显式绑定到这些程序。

一次进程处理一次 generator/generate 请求。按任务与方法顺序调用回调，方法上下文固定 owner、接口绑定、当前方法、当前 Cone 和 core。查询复用 stdio，按 UTF-8 字节数分帧，一个请求完成后才开始下一次查询。查询失败可捕获并继续，传输失败终止会话。类型与成员缓存在当前方法内，导出查找按实际 provider 和路径确定。未返回正文交给编译器检查。错误和警告保留逻辑源码位置与关联说明。

协议中的类型引用和签名保留原始 JSON。常用接口按用途区分方法、类型、名义声明和注解身份。原始查询结果保持协议形状，调用方可以继续访问方法、参数、注解和正文等全部字段。生成器不解析用户源码，不执行用户默认值，也不依赖其它生成器的输出。

## 生成规则

codec 与 CLI 遵守 [Scoop 语言规范](https://github.com/scoop-lang/scoop/blob/main/docs/specs/SCOOP-SPEC.md) 的第 11.13、12.7 节。共享层负责名称转义、局部 import、主构造参数与存储的关联，以及缺省实参的构造。按原始声明判断 Option 的可省略性，按应用类型选 codec 或参数解析器。直接布尔字面量、None 和空数组可以在缺失时补值。其它默认值由省略实参的普通调用处理，保留定义处求值行为。

scoop.codec 独立选择编码与解码策略，覆盖 record、enum、tuple、递归、容器、显式依赖和伴生对象。scoop.cli 生成 CliArguments 的 entries 和 bind，复用 scoop.cli 库的扫描、转换和帮助逻辑。scoop.db 对应 [数据库规范](https://github.com/scoop-lang/scoop-base-cones/blob/main/src/scoop.db/docs/specs/SCOOP-DB-SPEC.md) 的行映射，按主构造参数顺序生成 RowWriter 和 RowReader。注入的 ColumnCodec 优先于内置转换，嵌套记录使用对应方向的伴生对象。读入时先完成列校验，再求值缺省实参。写出时按 DbColumn 区分缺列与显式 SQL NULL。三个宿主程序自身不依赖派生 codec、生成式命令行绑定或数据库驱动。
