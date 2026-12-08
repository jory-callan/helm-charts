{{/*
通用命名 / 标签 / 注解 / 默认值。

所有 helper 均以 chart 名 "generic-app." 为前缀：
Helm 的 define 在整次渲染中全局可见，作为 subchart 使用时前缀可避免与其他 chart 冲突。

约定：values 中尽量不写默认值，默认值由模板用 default / 条件判断提供。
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

{{- define "generic-app.workloadKind" -}}
{{- default "Deployment" .Values.workloadKind -}}
{{- end -}}

{{- define "generic-app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "generic-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
资源名：<fullname>-<name>；name 为空时为 <fullname>。
参数：dict "root" $ "name" <可选后缀>
*/}}
{{- define "generic-app.resourceName" -}}
{{- $base := include "generic-app.fullname" .root -}}
{{- if .name -}}
{{- printf "%s-%s" $base .name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $base -}}
{{- end -}}
{{- end -}}

{{/* StatefulSet 的 headless Service 名：<statefulset.serviceName 或 fullname>-headless */}}
{{- define "generic-app.headlessServiceName" -}}
{{- $sts := default dict .Values.statefulset -}}
{{- $base := default (include "generic-app.fullname" .) $sts.serviceName -}}
{{- printf "%s-headless" $base | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
统一标签合并，避免字符串拼接产生重复键。
优先级：内置标签 > 资源级 labels > common.labels；selector 保留键不允许被覆盖。
参数：dict "root" $ "extra" <可选 dict>
*/}}
{{- define "generic-app.labelsWith" -}}
{{- $root := .root -}}
{{- $common := default dict (default dict $root.Values.common).labels -}}
{{- $base := omit $common "app.kubernetes.io/name" "app.kubernetes.io/instance" "app.kubernetes.io/managed-by" "helm.sh/chart" -}}
{{- $extra := omit (default dict .extra) "app.kubernetes.io/name" "app.kubernetes.io/instance" "app.kubernetes.io/managed-by" "helm.sh/chart" -}}
{{- $labels := merge (dict) $extra $base -}}
{{- $_ := set $labels "helm.sh/chart" (include "generic-app.chart" $root) -}}
{{- $_ := set $labels "app.kubernetes.io/name" (include "generic-app.name" $root) -}}
{{- $_ := set $labels "app.kubernetes.io/instance" $root.Release.Name -}}
{{- $_ := set $labels "app.kubernetes.io/managed-by" $root.Release.Service -}}
{{- toYaml $labels -}}
{{- end -}}

{{/* 仅根上下文时使用 */}}
{{- define "generic-app.labels" -}}
{{- include "generic-app.labelsWith" (dict "root" . "extra" dict) -}}
{{- end -}}

{{- define "generic-app.serviceAccountName" -}}
{{- $sa := default dict .Values.serviceAccount -}}
{{- $create := true -}}
{{- if kindIs "bool" $sa.create -}}{{- $create = $sa.create -}}{{- end -}}
{{- if $create -}}
{{- default (include "generic-app.fullname" .) $sa.name -}}
{{- else -}}
{{- default "default" $sa.name -}}
{{- end -}}
{{- end -}}

{{/*
common.annotations 与资源自身注解合并，资源自身优先。
sprig merge 以第一个参数为准，因此 extra 放在 dst 位置。
*/}}
{{- define "generic-app.annotations" -}}
{{- $common := default dict (default dict .root.Values.common).annotations -}}
{{- $merged := merge (deepCopy (default dict .extra)) $common -}}
{{- if $merged -}}
{{- toYaml $merged -}}
{{- end -}}
{{- end -}}

{{/*
monitor 端口：显式 monitor.port 优先；
type=service 时在 services 中查找名为 metrics 的端口；
type=pod 时取第一个容器的第一个端口名。
找不到时直接失败，避免静默抓错端口。
*/}}
{{- define "generic-app.monitorPort" -}}
{{- $m := default dict .Values.monitor -}}
{{- if $m.port -}}
{{- $m.port -}}
{{- else if eq (default "service" $m.type) "service" -}}
{{- $found := "" -}}
{{- range $s := .Values.services -}}
{{- range $p := $s.ports -}}
{{- if and (eq $p.name "metrics") (not $found) -}}
{{- $found = $p.name -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if not $found -}}
{{- fail "monitor.port 未设置，且 services 中没有名为 metrics 的端口；请显式设置 monitor.port 或命名端口" -}}
{{- end -}}
{{- $found -}}
{{- else -}}
{{- $containers := (default dict (default dict .Values.podTemplate).spec).containers -}}
{{- $ports := (first $containers).ports -}}
{{- if not $ports -}}
{{- fail "monitor.type=pod 且 monitor.port 未设置，但第一个容器没有端口" -}}
{{- end -}}
{{- (first $ports).name -}}
{{- end -}}
{{- end -}}
