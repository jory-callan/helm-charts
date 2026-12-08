# helm-charts

通用 Helm charts 与应用部署 values。

## 目录

- `charts/generic-app`：通用应用 chart (透传只注入 metadata)
- `apps/<name>/values.yaml`：各应用的部署 values 覆盖

## 使用

```bash
helm install my-app ./charts/generic-app -f apps/webhook2im/values.yaml
```
