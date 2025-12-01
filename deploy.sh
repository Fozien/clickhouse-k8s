#!/bin/bash

set -e  # Прерывать выполнение при ошибках

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Функции для красивого вывода
print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_info() {
    echo -e "${BLUE}[i]${NC} $1"
}

print_step() {
    echo -e "\n${YELLOW}==>${NC} $1"
}

# Название релиза и namespace
RELEASE_NAME="${RELEASE_NAME:-clickhouse-release}"
NAMESPACE="${NAMESPACE:-default}"
CHART_PATH="./clickhouse"

print_step "Развертывание ClickHouse в Kubernetes"
print_info "Релиз: $RELEASE_NAME"
print_info "Namespace: $NAMESPACE"

# Проверка зависимостей
print_step "Проверка зависимостей..."

check_command() {
    if command -v "$1" &> /dev/null; then
        print_success "$1 установлен"
        return 0
    else
        print_error "$1 не найден"
        return 1
    fi
}

DEPENDENCIES_OK=true

check_command kubectl || DEPENDENCIES_OK=false
check_command helm || DEPENDENCIES_OK=false

if [ "$DEPENDENCIES_OK" = false ]; then
    print_error "Не все зависимости установлены"
    echo ""
    print_info "Установите недостающие компоненты:"
    echo "  Arch/Manjaro: sudo pacman -S kubectl helm minikube"
    echo "  Ubuntu/Debian: sudo snap install kubectl helm --classic"
    exit 1
fi

# Проверка подключения к Kubernetes кластеру
print_step "Проверка подключения к Kubernetes..."

if kubectl cluster-info &> /dev/null; then
    print_success "Подключение к кластеру установлено"
    CURRENT_CONTEXT=$(kubectl config current-context)
    print_info "Текущий контекст: $CURRENT_CONTEXT"
else
    print_error "Не удалось подключиться к Kubernetes кластеру"
    echo ""
    print_info "Убедитесь, что кластер запущен:"
    echo "  minikube: minikube start"
    echo "  kind: kind create cluster"
    exit 1
fi

# Проверка существования Helm chart
print_step "Проверка Helm chart..."

if [ ! -d "$CHART_PATH" ]; then
    print_error "Helm chart не найден по пути: $CHART_PATH"
    exit 1
fi

print_success "Helm chart найден"

# Валидация Helm chart
print_step "Валидация Helm chart..."

if helm lint "$CHART_PATH"; then
    print_success "Helm chart валиден"
else
    print_error "Helm chart содержит ошибки"
    exit 1
fi

# Проверка существующего релиза
print_step "Проверка существующего релиза..."

if helm status "$RELEASE_NAME" -n "$NAMESPACE" &> /dev/null; then
    print_info "Релиз $RELEASE_NAME уже существует"
    read -p "Хотите обновить существующий релиз? [y/N]: " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_step "Обновление релиза..."
        helm upgrade "$RELEASE_NAME" "$CHART_PATH" -n "$NAMESPACE"
        print_success "Релиз обновлен"
    else
        print_info "Пропуск установки"
        exit 0
    fi
else
    # Установка нового релиза
    print_step "Установка ClickHouse..."
    
    # Можно передать кастомные значения через переменные окружения
    HELM_ARGS=""
    
    if [ ! -z "$CLICKHOUSE_VERSION" ]; then
        HELM_ARGS="$HELM_ARGS --set clickhouse.version=$CLICKHOUSE_VERSION"
        print_info "Используется версия ClickHouse: $CLICKHOUSE_VERSION"
    fi
    
    helm install "$RELEASE_NAME" "$CHART_PATH" -n "$NAMESPACE" $HELM_ARGS
    
    if [ $? -eq 0 ]; then
        print_success "ClickHouse успешно установлен"
    else
        print_error "Ошибка при установке ClickHouse"
        exit 1
    fi
fi

# Ожидание готовности пода
print_step "Ожидание запуска пода..."

kubectl wait --for=condition=ready pod \
    -l app.kubernetes.io/name=clickhouse \
    -n "$NAMESPACE" \
    --timeout=300s

if [ $? -eq 0 ]; then
    print_success "Под успешно запущен"
else
    print_error "Таймаут ожидания запуска пода"
    print_info "Проверьте статус: kubectl get pods -n $NAMESPACE"
    print_info "Проверьте логи: kubectl logs -l app.kubernetes.io/name=clickhouse -n $NAMESPACE"
    exit 1
fi

# Получение информации о развертывании
print_step "Информация о развертывании"

POD_NAME=$(kubectl get pods -l app.kubernetes.io/name=clickhouse -n "$NAMESPACE" -o jsonpath='{.items[0].metadata.name}')
SERVICE_NAME=$(kubectl get svc -l app.kubernetes.io/name=clickhouse -n "$NAMESPACE" -o jsonpath='{.items[0].metadata.name}')

print_info "Pod: $POD_NAME"
print_info "Service: $SERVICE_NAME"

# Получение версии ClickHouse
CH_VERSION=$(kubectl exec -n "$NAMESPACE" "$POD_NAME" -- clickhouse-client --query "SELECT version()" 2>/dev/null || echo "не удалось получить")
print_info "Версия ClickHouse: $CH_VERSION"

# Финальная информация
echo ""
print_success "Развертывание завершено!"
echo ""
print_info "Полезные команды:"
echo ""
echo "  # Проверить статус:"
echo "  kubectl get all -n $NAMESPACE"
echo ""
echo "  # Подключиться к ClickHouse:"
echo "  kubectl exec -it -n $NAMESPACE $POD_NAME -- clickhouse-client"
echo ""
echo "  # Просмотр логов:"
echo "  kubectl logs -n $NAMESPACE $POD_NAME -f"
echo ""
echo "  # Проброс порта для локального доступа:"
echo "  kubectl port-forward -n $NAMESPACE svc/$SERVICE_NAME 8123:8123"
echo "  # Затем: curl http://localhost:8123/ping"
echo ""
echo "  # Проверить Helm релиз:"
echo "  helm status $RELEASE_NAME -n $NAMESPACE"
echo ""
echo "  # Удалить развертывание:"
echo "  ./cleanup.sh"
echo ""