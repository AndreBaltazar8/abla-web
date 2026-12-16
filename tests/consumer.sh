#!/usr/bin/env bash
# Run from the repository root. Exercise the working tree as a dependency:
# only the consuming project can approve the clients' native definitions.
set -euo pipefail
compiler=$1
tmp=$(mktemp -d "$PWD/build/consumer.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
web=$tmp/web
app=$tmp/app
mkdir -p "$web" "$app"
cp -R src abla.toml "$web/"
git -C "$web" init -q -b main
git -C "$web" add -- src abla.toml
git -C "$web" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm "Local consumer fixture"

# Reuse the pinned client revisions rather than resolving their latest HEADs.
cp abla.lock "$app/"
cat >>"$app/abla.lock" <<EOF

[[package]]
name = "abla-web"
provider = "git"
identity = "git:$web"
source = "$web"
selector-kind = "branch"
selector = "main"
revision = "$(git -C "$web" rev-parse HEAD)"
digest = "$(git -C "$web" rev-parse 'HEAD^{tree}')"
entry = "src/abla-web.ab"
EOF

manifest() {
    echo 'name = "consumer"'
    echo 'entry = "main.ab"'
    if (( $# )); then
        echo '[dependencyCompileCapabilities]'
        printf '%s = ["trusted.native"]\n' "$@"
    fi
}

cat >"$app/main.ab" <<EOF
compile fun webSource(): ImportSource = gitImportSource("abla-web", "$web", "branch", "main")
compile fun basicSource(): ImportSource = importSubpath(webSource(), "basic")
import basicSource()
import "abla/http"

fun hello(context: WebContext): HttpResponse = httpText("works")
fun main: int {
    val app = webApp()
    app.use(webSecurityHeaders())
    app.get("/hello", hello)
    val response = app.dispatch(httpGet("/hello"))
    if (response.status == 200 && response.body == "works") 42 else 1
}
EOF

build() {
    "$compiler" build --project "$app" --fast --no-cache -o "$app/out"
}
check_response() {
    build
    local status=0
    "$app/out" || status=$?
    [[ $status == 42 ]] || { echo "consumer exited $status" >&2; exit 1; }
}

manifest >"$app/abla.toml"
check_response
sed 's/^import basicSource()/import webSource()/' "$app/main.ab" >"$tmp/main.ab"
mv "$tmp/main.ab" "$app/main.ab"
clients=(abla-postgres abla-redis abla-nats)
for missing in "${clients[@]}"; do
    grants=()
    for client in "${clients[@]}"; do
        if [[ $client != "$missing" ]]; then grants+=("$client"); fi
    done
    manifest "${grants[@]}" >"$app/abla.toml"
    if build >"$tmp/log" 2>&1; then
        echo "umbrella accepted without $missing" >&2
        exit 1
    fi
    grep -Fq "error[E_PACKAGE_TRUSTED_DENIED]: dependency '$missing'" "$tmp/log" ||
        { cat "$tmp/log" >&2; exit 1; }
done
manifest "${clients[@]}" >"$app/abla.toml"
check_response
echo "consumer: basic needs no grants, umbrella needs all three clients"
