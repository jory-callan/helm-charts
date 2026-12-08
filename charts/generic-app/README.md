# generic-app

- 设计思路：只做「通用底座 + 元数据注入」，业务负载全部由 values 透传，chart 不绑定任何具体应用。
- 一个 release 只渲染一个 workload（Deployment 或 StatefulSet）。
- 约定优于配置：统一注入 name / instance / version / managed-by / chart 五类 labels。
- `name` 必填：同时作为资源名和 `app.kubernetes.io/name`。
- `appVersion` 必填：只用于 `app.kubernetes.io/version`，不猜、不回退。
- 不做隐式魔法：不自动拼 fullname、不自动挂载 ConfigMap/Secret。
- selector、scaleTargetRef 等关联字段由 chart 强制注入，用户传入会被忽略。
- 除 chart 接管的字段外，spec 原样透传，不二次加工。
- 示例资源默认不启用，实际资源由 `apps/<name>/values.yaml` 提供。
- 资源名由用户显式给出，chart 不做 release 级拼接。

## 适用

- 多个内部应用共享同一套部署规范（labels、PDB、HPA、监控、Ingress/HTTPRoute 形态一致）。
- 已有自己的镜像和配置，只希望 Helm 负责渲染与版本化。
- 希望用一份 values 描述「应用长什么样」，而不是维护 N 份重复模板。

## 不适用

- 需要 chart 生成业务配置、跑初始化 Job、迁移或复杂依赖编排。
- 需要在同一 namespace 里靠 release 名自动隔离资源（同名会冲突）。
- 需要大量条件分支、子 chart 组合或应用特定的部署逻辑。
