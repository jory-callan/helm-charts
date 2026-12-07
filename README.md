# helm-charts

通用 Helm charts 与应用部署 values。

## 目录

- `charts/generic-app`：通用应用 chart（Deployment/StatefulSet、Ingress/HTTPRoute、ServiceMonitor/PodMonitor、ConfigMap/Secret 挂载）
- `apps/<name>/values.yaml`：各应用的部署 values 覆盖

## 使用

```bash
helm install my-app ./charts/generic-app -f apps/webhook2im/values.yaml
```

常用覆盖：镜像 `podTemplate.spec.containers[0].image`、副本 `deployment.replicas`、域名 `ingress.hosts` / `httpRoute.hostnames`、监控 `monitor.enabled`。完整字段见 `charts/generic-app/values.yaml`。
