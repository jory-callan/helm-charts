{{/*
通用命名 / 标签 / 注解 / 校验。

所有 helper 均以 chart 名 "generic-app." 为前缀：
Helm 的 define 在整次渲染中全局可见，作为 subchart 使用时前缀可避免与其他 chart 冲突。
*/}}

{{- define "generic-app.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "generic-app.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "generic-app.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* selector 只使用固定计算的 name / instance，不允许 common.labels 覆盖（见 validate）。 */}}
{{- define "generic-app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "generic-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/* 资源通用标签；common.labels 中除保留键外的额外标签会合并进来。 */}}
{{- define "generic-app.labels" -}}
helm.sh/chart: {{ include "generic-app.chart" . }}
{{ include "generic-app.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with (omit (default dict .Values.common.labels) "app.kubernetes.io/name" "app.kubernetes.io/instance" "app.kubernetes.io/managed-by" "helm.sh/chart") }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "generic-app.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "generic-app.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/*
common.annotations 与资源自身注解合并，资源自身优先。
sprig merge 以第一个参数为准，因此 extra 放在 dst 位置。
*/}}
{{- define "generic-app.annotations" -}}
{{- $merged := merge (deepCopy (default dict .extra)) (default dict .root.Values.common.annotations) -}}
{{- if $merged -}}
{{- toYaml $merged -}}
{{- end -}}
{{- end -}}

{{/* 统一校验：尽早失败，避免渲染出非法资源或空值。 */}}
{{- define "generic-app.validate" -}}
{{- $v := .Values -}}

{{/* 1. 工作负载类型 */}}
{{- if not (has $v.workloadKind (list "Deployment" "StatefulSet")) -}}
{{- fail (printf "workloadKind 只能是 Deployment 或 StatefulSet，当前为 %q" $v.workloadKind) -}}
{{- end -}}

{{/* 2. 容器列表不能为空（schema 通常会拦截，这里给出更明确的提示） */}}
{{- if not $v.podTemplate.spec.containers -}}
{{- fail "podTemplate.spec.containers 不能为空" -}}
{{- end -}}

{{/* 3. StatefulSet 需要 headless Service：本 chart 创建或使用外部已有名称 */}}
{{- if and (eq $v.workloadKind "StatefulSet") (not $v.service.enabled) (not $v.statefulset.serviceName) -}}
{{- fail "workloadKind=StatefulSet 需要 headless Service：请设 service.enabled=true，或指定已有的 statefulset.serviceName" -}}
{{- end -}}

{{/* 4. common.labels 不得覆盖不可变的 selector 键 */}}
{{- range $key, $_ := (default dict $v.common.labels) -}}
{{- if has $key (list "app.kubernetes.io/name" "app.kubernetes.io/instance") -}}
{{- fail (printf "common.labels 不能包含 selector 保留键 %q（selector 不可变，升级会失败）" $key) -}}
{{- end -}}
{{- end -}}

{{/* 5. Service 端口 */}}
{{- if $v.service.enabled -}}
{{- if not $v.service.ports -}}
{{- fail "service.enabled=true 时 service.ports 不能为空" -}}
{{- end -}}
{{- end -}}

{{/* 6. Ingress */}}
{{- if $v.ingress.enabled -}}
{{- if not $v.service.enabled -}}
{{- fail "ingress.enabled=true 需要 service.enabled=true（Ingress 后端指向本 chart 的 Service）" -}}
{{- end -}}
{{- if not $v.ingress.hosts -}}
{{- fail "ingress.enabled=true 时 ingress.hosts 不能为空" -}}
{{- end -}}
{{- if not (first $v.service.ports).name -}}
{{- fail "Ingress 通过端口名引用 Service，请为 service.ports[0] 设置 name" -}}
{{- end -}}
{{- end -}}

{{/* 7. HTTPRoute */}}
{{- if $v.httpRoute.enabled -}}
{{- if not $v.httpRoute.parentRefs -}}
{{- fail "httpRoute.enabled=true 时 httpRoute.parentRefs 不能为空" -}}
{{- end -}}
{{- if not $v.httpRoute.rules -}}
{{- if not $v.service.enabled -}}
{{- fail "httpRoute.rules 为空时会自动生成指向本 chart Service 的路由，需要 service.enabled=true" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* 8. 监控 */}}
{{- if $v.monitor.enabled -}}
{{- if not (has $v.monitor.type (list "service" "pod")) -}}
{{- fail (printf "monitor.type 只能是 service 或 pod，当前为 %q" $v.monitor.type) -}}
{{- end -}}
{{- if eq $v.monitor.type "service" -}}
{{- if not $v.service.enabled -}}
{{- fail "monitor.type=service 需要 service.enabled=true；没有 Service 时请改用 monitor.type=pod" -}}
{{- end -}}
{{- if and (not $v.monitor.port) (not (first $v.service.ports).name) -}}
{{- fail "monitor.port 为空时取 service.ports[0].name，请为端口命名或显式设置 monitor.port" -}}
{{- end -}}
{{- else -}}
{{- if not $v.monitor.port -}}
{{- $ports := (first $v.podTemplate.spec.containers).ports -}}
{{- if not $ports -}}
{{- fail "monitor.port 为空时取第一个容器的第一个端口名，但该容器未声明 ports；请命名端口或显式设置 monitor.port" -}}
{{- end -}}
{{- if not (first $ports).name -}}
{{- fail "monitor.port 为空时取第一个容器的第一个端口名，请为端口命名或显式设置 monitor.port" -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* 9. PDB：minAvailable / maxUnavailable 互斥，至少提供一个 */}}
{{- if $v.podDisruptionBudget.enabled -}}
{{- if and (kindIs "invalid" $v.podDisruptionBudget.minAvailable) (kindIs "invalid" $v.podDisruptionBudget.maxUnavailable) -}}
{{- fail "podDisruptionBudget 需至少设置 minAvailable 或 maxUnavailable 之一" -}}
{{- end -}}
{{- end -}}

{{/* 10. ConfigMap / Secret 挂载名与挂载路径唯一 */}}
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
