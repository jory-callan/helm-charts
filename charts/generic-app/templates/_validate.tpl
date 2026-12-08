{{/*
统一校验：尽早失败，避免渲染出非法资源或空值。
默认值已在模板/helper 中提供，这里只校验真正会导致非法清单的输入。
*/}}
{{- define "generic-app.validate" -}}
{{- $v := .Values -}}
{{- $kind := include "generic-app.workloadKind" . -}}

{{/* 1. 工作负载类型 */}}
{{- if not (has $kind (list "Deployment" "StatefulSet")) -}}
{{- fail (printf "workloadKind 只能是 Deployment 或 StatefulSet，当前为 %q" $kind) -}}
{{- end -}}

{{/* 2. 容器列表不能为空（schema 通常会拦截，这里给出更明确的提示） */}}
{{- $containers := (default dict (default dict $v.podTemplate).spec).containers -}}
{{- if not $containers -}}
{{- fail "podTemplate.spec.containers 不能为空" -}}
{{- end -}}

{{/* 3. common.labels 不得覆盖不可变的 selector 键 */}}
{{- range $key, $_ := (default dict (default dict $v.common).labels) -}}
{{- if has $key (list "app.kubernetes.io/name" "app.kubernetes.io/instance") -}}
{{- fail (printf "common.labels 不能包含 selector 保留键 %q（selector 不可变，升级会失败）" $key) -}}
{{- end -}}
{{- end -}}

{{/* 4. services 资源名唯一 */}}
{{- $names := dict -}}
{{- range $s := default (list) $v.services -}}
{{- $n := include "generic-app.resourceName" (dict "root" $ "name" $s.name) -}}
{{- if hasKey $names $n -}}
{{- fail (printf "services 中资源名 %q 重复：请为每项设置唯一的 name" $n) -}}
{{- end -}}
{{- $_ := set $names $n true -}}
{{- end -}}

{{/* 5. Ingress / HTTPRoute：spec 原样透传，只要求非空 */}}
{{- range $i, $ing := default (list) $v.ingresses -}}
{{- if not $ing.spec -}}
{{- fail (printf "ingresses[%d] 缺少 spec：该字段原样透传，请提供完整的 Ingress spec" $i) -}}
{{- end -}}
{{- end -}}
{{- range $i, $route := default (list) $v.httpRoutes -}}
{{- if not $route.spec -}}
{{- fail (printf "httpRoutes[%d] 缺少 spec：该字段原样透传，请提供完整的 Gateway API HTTPRoute spec" $i) -}}
{{- end -}}
{{- end -}}

{{/* 6. 监控 */}}
{{- $m := default dict $v.monitor -}}
{{- if $m.enabled -}}
{{- $mt := default "service" $m.type -}}
{{- if not (has $mt (list "service" "pod")) -}}
{{- fail (printf "monitor.type 只能是 service 或 pod，当前为 %q" $mt) -}}
{{- end -}}
{{- if and (eq $mt "service") (not $v.services) -}}
{{- fail "monitor.type=service 需要至少一个 services 条目；没有 Service 时请改用 monitor.type=pod" -}}
{{- end -}}
{{- end -}}

{{/* 7. HPA */}}
{{- $hpa := default dict $v.horizontalPodAutoscaler -}}
{{- if $hpa.enabled -}}
{{- $min := default 1 $hpa.minReplicas -}}
{{- $max := default 5 $hpa.maxReplicas -}}
{{- if lt (int $max) (int $min) -}}
{{- fail (printf "horizontalPodAutoscaler.maxReplicas(%v) 不能小于 minReplicas(%v)" $max $min) -}}
{{- end -}}
{{- end -}}

{{/* 8. ConfigMap / Secret 挂载名与挂载路径唯一 */}}
{{- $mountNames := dict -}}
{{- $mountPaths := dict -}}
{{- range $item := concat (default (list) $v.configMaps) (default (list) $v.secrets) -}}
{{- if and (ne $item.enabled false) $item.mountPath -}}
{{- if hasKey $mountNames $item.name -}}
{{- fail (printf "configMaps/secrets 中挂载名 %q 重复：volume 名必须唯一" $item.name) -}}
{{- end -}}
{{- if hasKey $mountPaths $item.mountPath -}}
{{- fail (printf "挂载路径 %q 重复：同一路径不能被多个 ConfigMap/Secret 挂载" $item.mountPath) -}}
{{- end -}}
{{- $_ := set $mountNames $item.name true -}}
{{- $_ := set $mountPaths $item.mountPath true -}}
{{- end -}}
{{- end -}}

{{- end -}}
