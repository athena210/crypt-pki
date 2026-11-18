#!/bin/sh

# VARFILE="./templates.var"
VARFILE="$1"
if [ -z "$VARFILE"  ] || [ ! -f "$VARFILE" ]; then
    echo "No var file: $VARFILE"
    exit 1
fi

FILEPREFIX="$2"

. "$VARFILE"

USE_VARS='\
$PREPARE_TEMPLATE_SERVER_STRONG \
$PREPARE_TEMPLATE_SERVER_COMPAT \
$PREPARE_TEMPLATE_PORT_STRONG \
$PREPARE_TEMPLATE_PORT_COMPAT \
$PREPARE_TEMPLATE_ROLES \
$PREPARE_TEMPLATE_PASSWORD \
'

find ./tpl -maxdepth 1 -type f | while read -r srcfile; do
    rm -f "$srcfile"
done

find ./tpl/prepare -maxdepth 1 -type f ! -name '*.sh' | while read -r srcfile; do
    fname="$FILEPREFIX-$(basename "$srcfile")"
    envsubst "$USE_VARS" < "$srcfile" > "./tpl/$fname"
done


