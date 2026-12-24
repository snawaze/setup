# Web server (OpenLiteSpeed or Apache) + PHP + MySQL + phpMyAdmin. Sourced by setup.sh.
#
# web_ask      asks every question first
# web_install  then installs everything without stopping

LSWS=/usr/local/lsws
LS_REPO="https://rpms.litespeedtech.com/debian/ CODENAME main"
LS_KEYS="https://rpms.litespeedtech.com/debian/lst_repo.gpg https://rpms.litespeedtech.com/debian/lst_debian_repo.gpg"
PHP_PPA="https://ppa.launchpadcontent.net/ondrej/php/ubuntu CODENAME main"
PHP_PPA_KEY="https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x14AA40EC0831756756D7F66C4F4EA0AAE5267A6C"
PMA_URL="https://www.phpmyadmin.net/downloads/phpMyAdmin-latest-english.tar.gz"

WEB=""          # ols | apache | ""
PHP_PICK=""     # "8.3 8.2"
PHP_DEFAULT=""  # "8.3"
DB_PW=""        # new MySQL root password ("" = do not change)
WEB_KEEP=""     # 1 = a web server is already set up, only finish missing parts

ols_ok()    { pkg_ok openlitespeed; }
apache_ok() { pkg_ok apache2; }
lsname()    { echo "lsphp${1//./}"; }                    # 8.3 -> lsphp83
lsver()     { local v=${1#lsphp}; echo "${v:0:1}.${v:1}"; } # lsphp83 -> 8.3
pma_dir()   { [ "$WEB" = ols ] && echo "$LSWS/Example/html/phpmyadmin" || echo /usr/share/phpmyadmin; }
web_user()  { [ "$WEB" = ols ] && echo nobody:nogroup || echo www-data:www-data; }
mysql_socket_ok() { sudo mysql -e 'SELECT 1' >/dev/null 2>&1; }

# ---------- PHP versions this OS can install ----------
ols_repo() {
  [ -e /etc/apt/sources.list.d/litespeed.list ] && return
  add_repo litespeed "${LS_REPO/CODENAME/$CODENAME}" $LS_KEYS || bad "Could not add the LiteSpeed repository"
}
ols_versions()    { apt-cache pkgnames lsphp | grep -E '^lsphp[0-9]{2,}$' | sort -V | while read -r n; do lsver "$n"; done; }
apache_versions() { apt-cache pkgnames php | sed -nE 's/^php([0-9]+\.[0-9]+)-fpm$/\1/p' | sort -V; }
# ondrej/php has many PHP versions, but not for every Ubuntu release
apache_repo() {
  local before line=${PHP_PPA/CODENAME/$CODENAME}
  [ -e /etc/apt/sources.list.d/ondrej-php.list ] && return
  repo_ok "$line" || return 0
  before=$(apache_versions | wc -l)
  if add_repo ondrej-php "$line" "$PHP_PPA_KEY" && [ "$(apache_versions | wc -l)" -le "$before" ]; then
    remove_repo ondrej-php   # gave nothing new for this Ubuntu
  fi
}

# installed_pkgs PATTERN   names of installed packages matching a dpkg pattern
installed_pkgs() { dpkg-query -W -f='${Package} ${Status}\n' "$1" 2>/dev/null | awk '/ ok installed$/{print $1}'; }

# Fill WEB, PHP_PICK and PHP_DEFAULT from what is already installed
web_detect() {
  local n
  if ols_ok; then
    WEB=ols
    PHP_PICK=$(installed_pkgs 'lsphp*' | grep -E '^lsphp[0-9]{2,}$' | while read -r n; do lsver "$n"; done | sort -V | tr '\n' ' ')
    n=$(sudo sed -nE 's#^\s*path\s+\S*(lsphp[0-9]+)/bin/lsphp\s*$#\1#p' $LSWS/conf/httpd_config.conf 2>/dev/null | head -1)   # root-only file
    PHP_DEFAULT=$([ -n "$n" ] && lsver "$n")
  else
    WEB=apache
    PHP_PICK=$(installed_pkgs 'php*-fpm' | sed -nE 's/^php([0-9]+\.[0-9]+)-fpm$/\1/p' | sort -V | tr '\n' ' ')
    PHP_DEFAULT=$(ls /etc/apache2/conf-enabled/ 2>/dev/null | sed -nE 's/^php([0-9]+\.[0-9]+)-fpm\.conf$/\1/p' | head -1)
  fi
}

# ---------- questions ----------
# web_ask         always asks (bash setup.sh --web)
# web_ask auto    full run: if a web server is already installed, keep it without asking
web_ask() {
  local pick tag1="" tag2="" list=() opts=() i n def
  section "Web server"
  if [ "$1" = auto ] && { ols_ok || apache_ok; }; then
    get_sudo; web_detect; WEB_KEEP=1
    ok "$([ $WEB = ols ] && echo OpenLiteSpeed || echo Apache) ${CD}already installed (PHP ${PHP_PICK% }). To change it: bash setup.sh --web${C0}"
    db_ask; return
  fi
  ols_ok && tag1=" ${CD}(installed)${C0}"
  apache_ok && tag2=" ${CD}(installed)${C0}"
  ask_choice pick "Which web server do you want?" 1 \
    "OpenLiteSpeed (OLS) + LSPHP$tag1" "Apache + PHP-FPM$tag2" "Skip, no web server"
  case $pick in 1) WEB=ols;; 2) WEB=apache;; *) WEB=""; skip "Web server, PHP, MySQL and phpMyAdmin skipped"; return;; esac

  get_sudo; work_dir; apt_update
  if [ $WEB = ols ]; then ols_repo; mapfile -t list < <(ols_versions)
  else apache_repo; mapfile -t list < <(apache_versions); fi
  if [ ${#list[@]} = 0 ]; then bad "No PHP version found for Ubuntu $UVER"; WEB=""; return; fi
  for v in "${list[@]}"; do
    if [ $WEB = ols ]; then n=$(lsname "$v"); else n=php$v-fpm; fi
    opts+=("PHP $v  ${CD}($n)${C0}$(pkg_ok "$n" && echo " ${CG}installed${C0}")")
  done
  [ $WEB = apache ] && [ ${#list[@]} = 1 ] && info "Only PHP ${list[0]} is available for Apache on Ubuntu $UVER"
  ask_multi pick "Which $([ $WEB = ols ] && echo LSPHP || echo PHP) versions do you need?" ${#list[@]} "${opts[@]}"
  PHP_PICK=""; for i in $pick; do PHP_PICK+="${list[i-1]} "; done
  set -- $PHP_PICK
  if [ $# -gt 1 ]; then
    opts=("$@")
    ask_choice def "Which one should the web server use by default?" $# "${opts[@]}"
    PHP_DEFAULT=${!def}
  else PHP_DEFAULT=$1; fi
  db_ask
}

db_ask() {
  if pkg_ok mariadb-server; then
    info "MariaDB is already installed, MySQL will not be installed"
  elif pkg_ok mysql-server && ! mysql_socket_ok; then
    info "MySQL root already has a password, it will not be changed"
  else
    if pkg_ok mysql-server; then
      [ -n "$WEB_KEEP" ] && info "MySQL root has no password yet (only sudo can log in)"
      ask_yes "Set a MySQL root password now?" y || return 0
    fi
    ask_password DB_PW "MySQL root password" || info "No keyboard, root password not set"
  fi
}

# ---------- install ----------
php_exts_ols()    { local n=$1 e; echo "$n"; for e in common mysql curl intl opcache json imagick; do has_pkg "$n-$e" && echo "$n-$e"; done; }
php_exts_apache() { local v=$1 e; echo "php$v-fpm"; for e in cli mysql mbstring xml curl zip gd intl opcache bcmath; do has_pkg "php$v-$e" && echo "php$v-$e"; done; }
all_installed()   { local p; for p; do pkg_ok "$p" || return 1; done; }

# install_set "label" package...   skips if everything is there
install_set() {
  local label=$1; shift
  if all_installed "$@"; then ok "$label ${CD}already installed${C0}"; return; fi
  if apt_install "$label" "$@" && all_installed "$@"; then ok "$label ${CD}installed${C0}"
  else bad "$label: install failed"; log_tail; return 1; fi
}

OLS_CONF=$LSWS/conf/httpd_config.conf
OLS_VH=$LSWS/conf/vhosts/Example/vhconf.conf
port_used() { ss -ltn 2>/dev/null | grep -qE "[:.]$1\s"; }
ols_port()  { sudo sed -n '/^listener Default/,/^}/ s/^\s*address\s.*:\([0-9]*\).*/\1/p' $OLS_CONF 2>/dev/null | head -1; }

# Make the sample site usable: index.php as start page (else /phpmyadmin/ is a 404)
# and port 80 instead of 8088 when nothing else uses it. Restarts OLS if it changed something.
ols_configure() {
  local changed=""
  if ! sudo grep -qE '^\s*indexFiles\s.*index\.php' $OLS_VH; then
    sudo sed -Ei 's/^(\s*indexFiles\s+).*/\1index.php, index.html/' $OLS_VH && changed=1
    ok "Start page: index.php"
  fi
  if [ "$(ols_port)" = 8088 ] && ! port_used 80; then
    sudo sed -Ei '/^listener Default/,/^}/ s/^(\s*address\s+\*:)8088/\180/' $OLS_CONF && changed=1
    ok "Website moved to port 80 ${CD}(http://localhost/)${C0}"
  fi
  [ -n "$changed" ] && { spin "Restarting OpenLiteSpeed" sudo $LSWS/bin/lswsctrl restart || bad "OpenLiteSpeed did not restart"; }
  return 0
}

ols_install() {
  local v n pk bin
  install_set "[1/4] OpenLiteSpeed" openlitespeed || return 1
  for v in $PHP_PICK; do
    n=$(lsname "$v"); mapfile -t pk < <(php_exts_ols "$n")
    install_set "[2/4] PHP $v ($n)" "${pk[@]}"
  done
  bin=$LSWS/$(lsname "$PHP_DEFAULT")/bin/lsphp
  if [ -x "$bin" ]; then
    sudo sed -Ei "s#^(\s*path\s+)\S*lsphp[0-9]+/bin/lsphp\s*\$#\1$bin#" $LSWS/conf/httpd_config.conf
    ok "Web server PHP: $PHP_DEFAULT"
  fi
  sudo systemctl enable -q lsws 2>/dev/null
  spin "Restarting OpenLiteSpeed" sudo $LSWS/bin/lswsctrl restart || bad "OpenLiteSpeed did not restart"
  ols_configure
}

apache_install() {
  local v pk c
  if ! apache_ok && ss -ltn 2>/dev/null | grep -qE '[:.]80\s'; then
    info "Something else is already using port 80, Apache may not start"
  fi
  install_set "[1/4] Apache" apache2 || return 1
  for v in $PHP_PICK; do
    mapfile -t pk < <(php_exts_apache "$v")
    install_set "[2/4] PHP $v" "${pk[@]}"
  done
  sudo a2enmod -q proxy_fcgi setenvif >>"$LOG" 2>&1
  for c in /etc/apache2/mods-enabled/php*.load; do [ -e "$c" ] && sudo a2dismod -q "$(basename "$c" .load)" >>"$LOG" 2>&1; done
  for c in /etc/apache2/conf-enabled/php*-fpm.conf; do [ -e "$c" ] && sudo a2disconf -q "$(basename "$c" .conf)" >>"$LOG" 2>&1; done
  sudo a2enconf -q "php$PHP_DEFAULT-fpm" >>"$LOG" 2>&1
  for v in $PHP_PICK; do sudo systemctl enable -q --now "php$v-fpm" 2>>"$LOG"; done
  ok "Web server PHP: $PHP_DEFAULT"
  spin "Restarting Apache" sudo systemctl restart apache2 || { bad "Apache did not restart"; log_tail; }
}

mysql_install() {
  local p
  if pkg_ok mariadb-server; then ok "[3/4] MariaDB ${CD}already installed${C0}"
  else install_set "[3/4] MySQL server" mysql-server || return 1; fi
  sudo systemctl enable -q --now mysql 2>/dev/null || sudo systemctl enable -q --now mariadb 2>/dev/null
  [ -n "$DB_PW" ] || return 0
  # escape \ and ' for SQL; the password goes through stdin, never the command line
  p=${DB_PW//\\/\\\\}; p=${p//\'/\\\'}
  if printf "ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '%s';\nFLUSH PRIVILEGES;\n" "$p" | sudo mysql 2>>"$LOG" ||
     printf "ALTER USER 'root'@'localhost' IDENTIFIED BY '%s';\nFLUSH PRIVILEGES;\n" "$p" | sudo mysql 2>>"$LOG"; then
    ok "MySQL root password set ${CD}(log in with: mysql -u root -p)${C0}"
  else bad "MySQL root password was not set"; log_tail 3; fi
  DB_PW=""; p=""
}

pma_install() {
  local dir tgz sum secret
  dir=$(pma_dir)
  if [ -e "$dir/index.php" ] || { [ "$WEB" = apache ] && pkg_ok phpmyadmin; }; then
    ok "[4/4] phpMyAdmin ${CD}already installed${C0}"; return
  fi
  work_dir; tgz=$WORK/phpmyadmin.tar.gz
  download "$PMA_URL" "$tgz" "[4/4] phpMyAdmin" || { bad "phpMyAdmin download failed"; rm -f "$tgz"; return 1; }
  sum=$(curl -fsSL "$PMA_URL.sha256" 2>/dev/null | awk '{print $1}')
  if [ -n "$sum" ] && [ "$(sha256sum "$tgz" | awk '{print $1}')" != "$sum" ]; then
    bad "phpMyAdmin download is damaged (checksum mismatch)"; rm -f "$tgz"; return 1
  fi
  sudo mkdir -p "$dir"
  spin "Unpacking phpMyAdmin" sudo tar xzf "$tgz" -C "$dir" --strip-components=1 || { bad "phpMyAdmin unpack failed"; rm -f "$tgz"; return 1; }
  rm -f "$tgz"   # downloaded file is not needed any more
  secret=$(head -c 24 /dev/urandom | base64)
  sed "s|^\$cfg\['blowfish_secret'\] = ''|\$cfg['blowfish_secret'] = '$secret'|" "$dir/config.sample.inc.php" |
    { cat; echo "\$cfg['TempDir'] = '$dir/tmp';"; } | sudo tee "$dir/config.inc.php" >/dev/null
  sudo mkdir -p "$dir/tmp"; sudo chown -R "$(web_user)" "$dir/tmp"
  sudo chown "root:$(web_user | cut -d: -f2)" "$dir/config.inc.php"; sudo chmod 640 "$dir/config.inc.php"
  if [ "$WEB" = apache ]; then
    printf '%s\n' "Alias /phpmyadmin $dir" "<Directory $dir>" "    DirectoryIndex index.php" "    Require all granted" "</Directory>" \
      "<Directory $dir/tmp>" "    Require all denied" "</Directory>" | sudo tee /etc/apache2/conf-available/phpmyadmin.conf >/dev/null
    sudo a2enconf -q phpmyadmin >>"$LOG" 2>&1 && sudo systemctl reload apache2
  fi
  ok "[4/4] phpMyAdmin installed"
}

web_install() {
  [ -n "$WEB" ] || return 0
  section "Installing web server, PHP, MySQL, phpMyAdmin"
  get_sudo; work_dir
  if [ -n "$WEB_KEEP" ]; then
    ok "[1/4] $([ $WEB = ols ] && echo OpenLiteSpeed || echo Apache) ${CD}already installed${C0}"
    ok "[2/4] PHP ${PHP_PICK% } ${CD}already installed${C0}"
    [ $WEB = ols ] && ols_configure
  else
    if [ "$WEB" = ols ]; then ols_install; else apache_install; fi || { bad "Web server failed, MySQL and phpMyAdmin skipped"; return; }
    php_cli_menu
  fi
  mysql_install
  pma_install
  apt_clean
  web_summary
}

web_summary() {
  local port=""
  [ "$WEB" = ols ] && port=$(ols_port) && port=${port:+:$port} && [ "$port" = :80 ] && port=""
  echo
  echo "  ${CB}Your local server${C0}"
  echo "    Website      http://localhost$port/"
  echo "    phpMyAdmin   http://localhost$port/phpmyadmin/   ${CD}(user: root)${C0}"
  if [ "$WEB" = ols ]; then
    echo "    OLS WebAdmin https://localhost:7080/   ${CD}(login: sudo cat $LSWS/adminpasswd)${C0}"
    echo "    Web folder   $LSWS/Example/html"
  else
    echo "    Web folder   /var/www/html"
  fi
  echo "    PHP          $PHP_PICK${CD}(web server uses $PHP_DEFAULT)${C0}"
  command -v php >/dev/null && echo "    php command  $(php -r 'echo PHP_VERSION;' 2>/dev/null)  ${CD}($(readlink -f "$(command -v php)"))${C0}"
}

# ---------- the global "php" command ----------
PHP_LINK=/usr/local/bin/php
# Every PHP CLI on this PC, oldest first:  version|label|path
php_cli_list() {
  local b v
  for b in $LSWS/lsphp*/bin/php; do
    [ -x "$b" ] || continue
    v=${b#$LSWS/}; v=$(lsver "${v%%/*}")   # /usr/local/lsws/lsphp83/bin/php -> 8.3
    echo "$v|PHP $v  ${CD}(lsphp, $b)${C0}|$b"
  done
  for b in /usr/bin/php*; do
    [[ $b =~ /php([0-9]+\.[0-9]+)$ ]] && [ -x "$b" ] && echo "${BASH_REMATCH[1]}|PHP ${BASH_REMATCH[1]}  ${CD}(system, $b)${C0}|$b"
  done
}
php_cli_now() { local p; p=$(command -v php) && readlink -f "$p"; }

# php_cli_set PATH   points the "php" command to PATH
php_cli_set() {
  local path=$1
  if [[ $path == $LSWS/* ]]; then
    if [ -e $PHP_LINK ] && [ ! -L $PHP_LINK ]; then bad "$PHP_LINK is a real file, not replaced"; return 1; fi
    sudo ln -sfn "$path" $PHP_LINK
  else
    # drop our lsphp link so /usr/bin/php is used, then pick the version
    [ -L $PHP_LINK ] && [[ $(readlink $PHP_LINK) == $LSWS/* ]] && sudo rm -f $PHP_LINK
    sudo update-alternatives --set php "$path" >>"$LOG" 2>&1 || { bad "Could not switch /usr/bin/php"; return 1; }
  fi
  hash -r
  if [ "$(php_cli_now)" = "$(readlink -f "$path")" ]; then
    ok "php command -> PHP $(php -r 'echo PHP_VERSION;' 2>/dev/null) ${CD}(open a new terminal to use it)${C0}"
  else bad "Another php comes first in PATH: $(command -v php)"; fi
}

php_cli_menu() {
  local rows=() opts=() paths=() r v label path now def="" pick i=0
  mapfile -t rows < <(php_cli_list | sort -t'|' -k1,1V)
  [ ${#rows[@]} -gt 0 ] || { skip "No PHP found for the php command"; return; }
  now=$(php_cli_now)
  for r in "${rows[@]}"; do
    IFS='|' read -r v label path <<<"$r"; i=$((i + 1))
    [ "$(readlink -f "$path")" = "$now" ] && label+=" ${CG}current${C0}"
    opts+=("$label"); paths+=("$path")
    # suggest the web server's default version
    [[ $v = "$PHP_DEFAULT" && ( -z $def || $path == $LSWS/* && $WEB = ols || $path != $LSWS/* && $WEB = apache ) ]] && def=$i
  done
  def=${def:-$i}
  if [ ${#paths[@]} = 1 ]; then
    [ "$(readlink -f "${paths[0]}")" = "$now" ] && { ok "php command ${CD}already PHP ${rows[0]%%|*}${C0}"; return; }
    php_cli_set "${paths[0]}"; return
  fi
  ask_choice pick "Which PHP should the global 'php' command use?" "$def" "${opts[@]}" "Leave it as it is"
  [ "$pick" -le ${#paths[@]} ] || { skip "php command not changed"; return; }
  php_cli_set "${paths[pick-1]}"
}

php_cli() { section "PHP command"; get_sudo; php_cli_menu; }

web_check() {
  local p
  ols_ok && ok "OpenLiteSpeed"
  for p in $(dpkg-query -W -f='${Package}\n' 'lsphp*' 2>/dev/null | grep -E '^lsphp[0-9]{2,}$'); do pkg_ok "$p" && ok "LSPHP $(lsver "$p")"; done
  apache_ok && ok "Apache"
  for p in $(dpkg-query -W -f='${Package}\n' 'php*-fpm' 2>/dev/null); do pkg_ok "$p" && ok "PHP ${p#php} (Apache)"; done
  pkg_ok mysql-server && ok "MySQL"
  pkg_ok mariadb-server && ok "MariaDB"
  command -v php >/dev/null && ok "php command: PHP $(php -r 'echo PHP_VERSION;' 2>/dev/null) ${CD}($(php_cli_now))${C0}"
  { [ -e $LSWS/Example/html/phpmyadmin/index.php ] || [ -e /usr/share/phpmyadmin/index.php ]; } && ok "phpMyAdmin"
  ols_ok || apache_ok || skip "No web server"
}
