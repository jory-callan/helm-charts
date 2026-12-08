{{/* 应用名（必填）：同时作为 name label 与单例资源的 metadata.name */}}
{{- define "generic-app.name" -}}
{{- required "name 必填（.Values.name）" .Values.name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* selector 只使用稳定标签，避免版本变化触发不可变字段 */}}
{{- define "generic-app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "generic-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/* 默认 labels 固定输出，common.labels 只能追加非保留键 */}}
{{- define "generic-app.labels" -}}
{{- include "generic-app.validate" . -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | quote }}
{{ include "generic-app.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/version: {{ required "appVersion 必填（.Values.appVersion）" .Values.appVersion | quote }}
{{- range $key, $value := (.Values.common.labels | default dict) }}
{{ $key }}: {{ $value | quote }}
{{- end }}
{{- end -}}

{{/* 校验 workload.kind 与保留键 */}}
{{- define "generic-app.validate" -}}
{{- if not (has (toString .Values.workload.kind) (list "Deployment" "StatefulSet")) -}}
{{- fail (printf "workload.kind 仅支持 Deployment 或 StatefulSet，当前为 %q" (toString .Values.workload.kind)) -}}
{{- end -}}
{{- $reservedLabels := list "app.kubernetes.io/name" "app.kubernetes.io/instance" "app.kubernetes.io/version" "app.kubernetes.io/managed-by" "helm.sh/chart" -}}
{{- range $key, $_ := (.Values.common.labels | default dict) }}
{{- if has $key $reservedLabels }}
{{- fail (printf "common.labels 禁止覆盖保留键 %q" $key) }}
{{- end }}
{{- end }}
{{- $reservedAnnotations := list "pod-checksum/configmap" "pod-checksum/secret" -}}
{{- range $key, $_ := (.Values.common.annotations | default dict) }}
{{- if has $key $reservedAnnotations }}
{{- fail (printf "common.annotations 禁止覆盖保留键 %q" $key) }}
{{- end }}
{{- end }}
{{- if not (default dict (default dict .Values.podTemplate).spec).containers }}
{{- fail "podTemplate.spec.containers 不能为空" }}
{{- end }}
{{- $root := . -}}
{{- range $type := list "services" "ingresses" "httpRoutes" "configMaps" "secrets" "persistentVolumeClaims" }}
{{- $seen := dict }}
{{- range $item := (index $root.Values $type | default list) }}
{{- if $item.enabled }}
{{- if not $item.name }}
{{- fail (printf "%s 中存在 enabled: true 但缺少 name 的条目" $type) }}
{{- end }}
{{- if hasKey $seen $item.name }}
{{- fail (printf "%s 中资源名 %q 重复" $type $item.name) }}
{{- end }}
{{- $_ := set $seen $item.name true }}
{{- end }}
{{- end }}
{{- end }}
{{- range $index, $item := (default list .Values.ingresses) }}
{{- if and $item.enabled (not $item.spec) }}
{{- fail (printf "ingresses[%d] 缺少 spec" $index) }}
{{- end }}
{{- end }}
{{- range $index, $item := (default list .Values.httpRoutes) }}
{{- if and $item.enabled (not $item.spec) }}
{{- fail (printf "httpRoutes[%d] 缺少 spec" $index) }}
{{- end }}
{{- end }}
{{- end -}}
