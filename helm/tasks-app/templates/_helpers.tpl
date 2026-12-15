{{- define "tasks-app.name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "tasks-app.fullname" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "tasks-app.labels" -}}
app.kubernetes.io/name: {{ include "tasks-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "tasks-app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "tasks-app.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
