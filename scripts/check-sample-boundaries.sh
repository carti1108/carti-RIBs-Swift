#!/usr/bin/env bash
# 샘플의 모듈 경계를 import 문으로 검사한다(ADR-0024, ADR-0027, ADR-0028, ADR-0048, ADR-0049).
#   µFeature: 피처 Impl은 자기 Interface와 Package.swift에 선언한 자식 Interface만 import한다.
#   채널 뷰 팩토리: 피처 Interface만 import하고 Impl은 모른다.
#   Core 계층: Foundation은 Infrastructure만 import한다. 화면은 Data·Infrastructure를 import하지 않는다.
#              Domain은 다른 Domain만, Data는 자기 영역 Domain만 import한다.
#   순수 뷰: UI 프레임워크만 import하고 공유 코드·브리지 타입을 import하지 않는다.
# 빌드가 필요 없어 어느 호스트에서나 돈다. 위반이 있으면 목록을 출력하고 1로 끝난다.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
samples="$repo/Samples"
modular="$samples/TodoModular"
failures=0

report() {
    echo "$1"
    failures=$((failures + 1))
}

# allow_swift_imports <디렉터리> <검사할 모듈 이름 정규식> <허용 모듈...>
# 정규식에 맞는 import 가운데 허용 목록에 없는 것을 위반으로 본다.
allow_swift_imports() {
    local dir="$1" pattern="$2"
    shift 2
    [ -d "$dir" ] || { report "없는 디렉터리: ${dir#"$repo"/}"; return; }
    local file module allowed candidate
    while IFS=: read -r file _ module; do
        allowed=no
        for candidate in "$@"; do
            [ "$module" = "$candidate" ] && allowed=yes
        done
        [ "$allowed" = yes ] || report "${file#"$repo"/}: import $module"
    done < <(
        grep -rnE --include='*.swift' "^[[:space:]]*(@testable[[:space:]]+)?import[[:space:]]+${pattern}([[:space:]]|\$)" "$dir" \
            | sed -E 's/^([^:]+):([0-9]+):[[:space:]]*(@testable[[:space:]]+)?import[[:space:]]+([A-Za-z0-9_]+).*/\1:\2:\4/' \
            || true
    )
}

# forbid_pattern <디렉터리> <파일 glob> <금지 정규식> <설명>
forbid_pattern() {
    local dir="$1" glob="$2" pattern="$3" label="$4"
    [ -d "$dir" ] || { report "없는 디렉터리: ${dir#"$repo"/}"; return; }
    local hit
    while IFS= read -r hit; do
        report "${hit#"$repo"/} ($label)"
    done < <(grep -rnE --include="$glob" "$pattern" "$dir" || true)
}

# Package.swift의 `feature("LoggedIn", interfaces: ["TodoList", "TodoDetail"])`에서 자식 피처 이름을 읽는다.
child_interfaces() {
    sed -nE "s/.*feature\\(\"$1\", interfaces: \\[([^]]*)\\].*/\\1/p" "$modular/Shared/Package.swift" \
        | tr -d '" ' | tr ',' '\n' | sed -E '/^$/d; s/^(.*)$/Feature\1Interface/'
}

any_feature='Feature[A-Za-z0-9_]*'
any_module='[A-Za-z0-9_]+'
channel_interfaces=()

for feature_dir in "$modular"/Shared/Features/*/; do
    feature_dir="${feature_dir%/}"
    feature="$(basename "$feature_dir")"
    # Common은 화면이 아니라 화면들이 함께 쓰는 표현 계층 도구다(ADR-0049).
    [ "$feature" = Common ] && continue
    own="Feature${feature}Interface"
    children=()
    while IFS= read -r child; do
        [ -n "$child" ] && children+=("$child")
    done < <(child_interfaces "$feature")

    # 공유 패키지: Impl과 Interface (ADR-0024)
    allow_swift_imports "$feature_dir/Sources" "$any_feature" "$own" ${children[@]+"${children[@]}"}
    allow_swift_imports "$feature_dir/Interface" "$any_feature" ${children[@]+"${children[@]}"}

    channel_interfaces+=("$own")
    allow_swift_imports "$modular/iOS/Features/$feature/Adapter" "$any_feature" "$own" "Feature${feature}UI"

    # 순수 뷰 (ADR-0027)
    allow_swift_imports "$modular/iOS/Features/$feature/UI" "$any_module" SwiftUI
done

# 채널 뷰 팩토리 (ADR-0048): Web·Android가 같이 쓰며 피처 Interface만 안다.
allow_swift_imports "$modular/Shared/Channel/Sources" "$any_feature" "${channel_interfaces[@]}"

# Core 계층 (ADR-0049): Foundation은 Infrastructure만 쓴다. 화면은 Data·Infrastructure를 모른다.
for shared_dir in Core/Domain Core/Data Core/Testing Features App Channel; do
    forbid_pattern "$modular/Shared/$shared_dir" '*.swift' '^[[:space:]]*import[[:space:]]+Foundation' 'Infrastructure 밖에서 Foundation을 import'
done
forbid_pattern "$modular/Shared/Features" '*.swift' \
    '^[[:space:]]*(@testable[[:space:]]+)?import[[:space:]]+[A-Za-z0-9_]*(Data|Infrastructure)([[:space:]]|$)' \
    '화면이 Data·Infrastructure를 import'

# Domain은 다른 영역의 Domain만, Data는 자기 영역의 Domain만 import한다(ADR-0049).
domains=()
for area_dir in "$modular"/Shared/Core/Domain/*/; do
    domains+=("$(basename "$area_dir")Domain")
done
for area_dir in "$modular"/Shared/Core/Domain/*/; do
    area="$(basename "$area_dir")"
    others=()
    for domain in "${domains[@]}"; do
        [ "$domain" = "${area}Domain" ] || others+=("$domain")
    done
    allow_swift_imports "$area_dir/Sources" "$any_module" ${others[@]+"${others[@]}"}
done
for area_dir in "$modular"/Shared/Core/Data/*/; do
    area="$(basename "$area_dir")"
    allow_swift_imports "$area_dir/Sources" "$any_module" "${area}Domain"
done

allow_swift_imports "$samples/iOSLogin/Sources/Views" "$any_module" SwiftUI
for gradle in "$modular"/Android/feature/*/ui/build.gradle.kts; do
    grep -qE '^[^/]*project\(":bridge"\)' "$gradle" && report "${gradle#"$repo"/} (순수 뷰 모듈이 :bridge에 의존)"
done
forbid_pattern "$modular/Web/features" 'view.tsx' '^import .* from "(\.\./|\./adapter)' '순수 뷰가 React 밖을 import'

if [ "$failures" -gt 0 ]; then
    echo "경계 위반 ${failures}건"
    exit 1
fi
echo "경계 위반 없음"
