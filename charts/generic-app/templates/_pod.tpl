{{/* Pod 模板：以 values.podTemplate 为 PodSpec 主体，注入 SA / ConfigMap & Secret 挂载 / checksum */}}
{{- define "generic-app.podTemplate" -}}
{{- $root := . -}}
{{- $pod := deepCopy .Values.podTemplate -}}
{{- $podMeta := default dict $pod.metadata -}}
{{- $spec := $pod.spec -}}

{{/* serviceAccountName 仅在用户未显式填写时注入，避免静默覆盖 */}}
{{- if not (hasKey $spec "serviceAccountName") -}}
{{- $_ := set $spec "serviceAccountName" (include "generic-app.serviceAccountName" .) -}}
{{- end -}}

{{/* 收集需挂载的 ConfigMap / Secret（enabled 默认 true，且配置了 mountPath）*/}}
{{- $mounts := list -}}
{{- range $cm := .Values.configMaps -}}
{{- if and (ne $cm.enabled false) $cm.mountPath -}}
{{- $src := $cm.existingName | default (printf "%s-%s" (include "generic-app.fullname" $root) $cm.name) -}}
{{- $mounts = append $mounts (dict "name" $cm.name "kind" "configMap" "src" $src "mountPath" $cm.mountPath "subPath" ($cm.subPath | default "")) -}}
{{- end -}}
{{- end -}}
{{- range $sec := .Values.secrets -}}
{{- if and (ne $sec.enabled false) $sec.mountPath -}}
{{- $src := $sec.existingName | default (printf "%s-%s" (include "generic-app.fullname" $root) $sec.name) -}}
{{- $mounts = append $mounts (dict "name" $sec.name "kind" "secret" "src" $src "mountPath" $sec.mountPath "subPath" ($sec.subPath | default "")) -}}
{{- end -}}
{{- end -}}

{{/* 追加 volumes（按 name 去重，保留用户在 podTemplate 中定义的 volume）*/}}
{{- if $mounts -}}
{{- $volumes := default (list) $spec.volumes -}}
{{- $volNames := list -}}
{{- range $v := $volumes }}{{ $volNames = append $volNames $v.name }}{{ end -}}
{{- range $m := $mounts -}}
{{- if not (has $m.name $volNames) -}}
{{- $vol := dict "name" $m.name -}}
{{- if eq $m.kind "configMap" -}}
{{- $_ := set $vol "configMap" (dict "name" $m.src) -}}
{{- else -}}
{{- $_ := set $vol "secret" (dict "secretName" $m.src) -}}
{{- end -}}
{{- $volumes = append $volumes $vol -}}
{{- $volNames = append $volNames $m.name -}}
{{- end -}}
{{- end -}}
{{- $_ := set $spec "volumes" $volumes -}}

{{/* 追加到每个容器与 initContainer 的 volumeMounts（按 name 去重）*/}}
{{- range $c := concat (default (list) $spec.containers) (default (list) $spec.initContainers) -}}
{{- $vm := default (list) $c.volumeMounts -}}
{{- $vmNames := list -}}
{{- range $e := $vm }}{{ $vmNames = append $vmNames $e.name }}{{ end -}}
{{- range $m := $mounts -}}
{{- if not (has $m.name $vmNames) -}}
{{- $mount := dict "name" $m.name "mountPath" $m.mountPath -}}
{{- if $m.subPath -}}{{- $_ := set $mount "subPath" $m.subPath -}}{{- end -}}
{{- $vm = append $vm $mount -}}
{{- $vmNames = append $vmNames $m.name -}}
{{- end -}}
{{- end -}}
{{- $_ := set $c "volumeMounts" $vm -}}
{{- end -}}
{{- end -}}

{{/* 可选 checksum/config：配置变更触发滚动更新 */}}
{{- $podAnn := deepCopy (default dict $podMeta.annotations) -}}
{{- if .Values.rolloutOnConfigChange -}}
{{- $_ := set $podAnn "checksum/config" (toYaml (dict "configMaps" .Values.configMaps "secrets" .Values.secrets) | sha256sum) -}}
{{- end -}}

{{/* pod 标签：selector 保留键不允许被 podTemplate.metadata.labels 覆盖 */}}
{{- $podLabels := omit (default dict $podMeta.labels) "app.kubernetes.io/name" "app.kubernetes.io/instance" -}}
metadata:
  labels:
    {{- include "generic-app.selectorLabels" . | nindent 4 }}
    {{- with $podLabels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- $ann := include "generic-app.annotations" (dict "root" . "extra" $podAnn) }}
  {{- with $ann }}
  annotations:
    {{- . | nindent 4 }}
  {{- end }}
spec:
  {{- toYaml $spec | nindent 2 }}
{{- end -}}
