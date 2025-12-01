#!/bin/bash

set -e

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_info() {
    echo -e "${BLUE}[i]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_step() {
    echo -e "\n${YELLOW}==>${NC} $1"
}

# Название релиза и namespace
RELEASE_NAME="${RELEASE_NAME:-clickhouse-release}"
NAMESPACE="${NAMESPACE:-default}"

print_step "Удаление ClickHouse из Kubernetes"
print_info "Релиз: $RELEASE_NAME"
print_info "Namespace: $NAMESPACE"

# Проверка существования релиза
if ! helm status "$RELEASE_NAME" -n "$NAMESPACE" &> /dev/null; then
    print_warning "Релиз $RELEASE_NAME не найден в namespace $NAMESPACE"
    exit 0
fi

# Подтверждение удаления
print_warning "Это действие удалит все ресурсы ClickHouse"
read -p "Продолжить? [y/N]: " -n 1 -r
echo

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    print_info "Отмена удаления"
    exit 0
fi

# Удаление Helm релиза
print_step "Удаление Helm релиза..."

helm uninstall "$RELEASE_NAME" -n "$NAMESPACE"

if [ $? -eq 0 ]; then
    print_success "Helm релиз удален"
else
    print_error "Ошибка при удалении релиза"
    exit 1
fi

# Проверка удаления ресурсов
print_step "Проверка удаления ресурсов..."

sleep 2

REMAINING_PODS=$(kubectl get pods -l app.kubernetes.io/name=clickhouse -n "$NAMESPACE" 2>/dev/null | grep -v NAME | wc -l)

if [ "$REMAINING_PODS" -eq 0 ]; then
    print_success "Все Pod'ы удалены"
else
    print_warning "Ещё остались Pod'ы: $REMAINING_PODS"
    print_info "Ожидание завершения удаления..."
    kubectl wait --for=delete pod -l app.kubernetes.io/name=clickhouse -n "$NAMESPACE" --timeout=60s || true
fi

# Проверка PVC
print_step "Проверка Persistent Volume Claims..."

PVC_COUNT=$(kubectl get pvc -n "$NAMESPACE" | grep clickhouse | wc -l)

if [ "$PVC_COUNT" -gt 0 ]; then
    print_warning "Обнаружены PVC с данными ClickHouse:"
    kubectl get pvc -n "$NAMESPACE" | grep clickhouse
    echo ""
    read -p "Удалить данные? [y/N]: " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        kubectl delete pvc -l app.kubernetes.io/name=clickhouse -n "$NAMESPACE"
        print_success "PVC удалены"
    else
        print_info "PVC сохранены (данные останутся)"
    fi
fi

echo ""
print_success "Удаление завершено!"
echo ""
print_info "Проверить оставшиеся ресурсы:"
echo "  kubectl get all -n $NAMESPACE"