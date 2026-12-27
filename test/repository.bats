#!/usr/bin/env bats

load helper

@test "run.sh and package.json have the same version" {
    version="$(node -p "require('$REPO/package.json').version")"
    [[ "$(./run.sh version)" == "simple-steem-docker $version"* ]]
}

@test "the README describes every command and setting" {
    for command in $(./run.sh help | sed -nE 's/^  ([a-z_]+) .*/\1/p'); do
        echo "command: $command"
        grep -q "^| \`${command}[ \`]" "$REPO/README.md"
    done
    for setting in $(grep -oE '^#?[A-Z_]+=' "$REPO/.env.example" | tr -d '#='); do
        echo "setting: $setting"
        grep -q "^| \`$setting\` " "$REPO/README.md"
    done
}

# Builds the website from a copy of its files, so that a test can change them.
build_site() {
    unset "${!GIT_@}" # In a Git hook, these variables point to the repository of the developer.
    export GIT_CONFIG_GLOBAL=/dev/null
    cp -R "$REPO"/{scripts,site} "$REPO"/*.md .
    ln -s "$REPO/node_modules" node_modules
    git init -q
    git -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m test
    node scripts/build-site.mjs
}

@test "the website has working links, a canonical URL per page, and a sitemap" {
    build_site
    cd dist/site
    pages=(*.html)
    [ "$(grep -c '<loc>' sitemap.xml)" -eq "${#pages[@]}" ]
    for page in "${pages[@]}"; do
        url="https://doctorlai.github.io/simple-steem-docker/${page/index.html/}"
        echo "$page: $url"
        grep -Fq "<link rel=\"canonical\" href=\"$url\" />" "$page"
        grep -Fq "<loc>$url</loc>" sitemap.xml
        [ "$(grep -c '{{\|<img' "$page")" -eq 0 ]
        while read -r link; do
            target="${link%%#*}"
            target="${target/.\//index.html}"
            echo "link: $link"
            [ -f "${target:-$page}" ]
            [[ "$link" != *"#"* ]] || grep -Fq "id=\"${link#*#}\"" "${target:-$page}"
        done < <(grep -oE 'href="[^":]+"' "$page" | cut -d'"' -f2)
    done
}

@test "the website leaves out only the badges and links at the top of the README" {
    build_site
    printf '\n<details>\n\nMore\n\n</details>\n' >>README.md
    node scripts/build-site.mjs
    grep -q '<h2 id="quick-start">' dist/site/index.html
    run ! grep -q 'shields.io\|on GitHub Pages' dist/site/index.html
}

@test "ads can be turned off and need a valid client ID" {
    build_site
    grep -q 'adsbygoogle.js?client=ca-pub-[0-9]*"' dist/site/index.html
    sed -i 's/"client": ".*"/"client": "wrong"/' site/config.json
    run node scripts/build-site.mjs
    [ "$status" -eq 1 ]
    sed -i 's/"enabled": true/"enabled": false/' site/config.json
    node scripts/build-site.mjs
    run ! grep -q adsbygoogle dist/site/index.html
}

@test "the node lists have no duplicates and no malformed lines" {
    cd "$REPO"
    [ "$(grep -vE '^(https://[a-z0-9./-]+|## .+|)$' steem-rpc-nodes.txt)" = "" ]
    [ "$(grep -vE '^(p2p-seed-node = [a-z0-9.-]+:[0-9]+( +# .*[^ ])?|## .+|)$' steem-seed-nodes.txt)" = "" ]
    [ "$(grep '^https' steem-rpc-nodes.txt | sort | uniq -d)" = "" ]
    [ "$(sed -nE 's/^p2p-seed-node = ([^ ]+).*/\1/p' steem-seed-nodes.txt | sort | uniq -d)" = "" ]
}
