#!/bin/bash

# Get value by key
get () {
   if [[ "$1" == "--help" ]];
   then
      echo "Usage: db get <database> <key>"
      exit 0
   elif [[ -z "$2" ]];
   then
      echo "No key provided"
      exit 3
   fi

   db=$1;
   key=$(echo -n "$2" | base64 -w 0);
   # Match the key literally; base64 output can contain / + =, which break
   # a sed s/// expression. awk's index() is a plain substring test.
   awk -v k="$key" 'index($0, k " ") == 1 { sub(/^[^ ]* /, ""); print; exit }' < "$db" | base64 -d
}

# List all keys
list () {
   if [[ "$1" == "--help" ]];
   then
      echo "Usage: db list <database>"
      exit 0
   fi

   db=$1;
   sed -nr "s/(^[^\ ]+)\ (.*$)/\1/p" $db | xargs -n 1 sh -c 'echo `echo -n $0 | base64 -d`'
}

# Get last added value 
last () {
   if [[ "$1" == "--help" ]];
   then
      echo "Usage: db last <database>"
      exit 0
   fi

   db=$1;
   sed -nr "\$s/(.*)\ (.*$)/\2/p;d" $db | base64 -d
}

# Give the second file the permissions and owner of the first.
copy_attributes () {
   cp --attributes-only --preserve=mode,ownership "$1" "$2" 2>/dev/null ||
      # BusyBox cp does not have these options. Only root can change the owner.
      { { chown "$(stat -Lc %u:%g "$1")" "$2" 2>/dev/null ||
         chgrp "$(stat -Lc %g "$1")" "$2"; } &&
         chmod "$(stat -Lc %a "$1")" "$2"; }
}

# Run awk with the given arguments on the database ($db) and save the result.
# The new file is private until it has the permissions and owner of the old one.
rewrite () {
   tmp=$(mktemp "$db.XXXXXX") || return 1
   # awk takes a file name with "=" for a variable, so use stdin.
   if ! { awk "$@" < "$db" > "$tmp" &&
      copy_attributes "$db" "$tmp" &&
      mv -f "$tmp" "$db"; };
   then
      rm -f "$tmp"
      return 1
   fi
}

# Put or updated record
put () {
   if [[ "$1" == "--help" ]];
   then
      echo "Usage: db put <database> <key> ?<value>"
      exit 0
   elif [[ -z "$2" ]];
   then
      echo "No key provided"
      exit 3
   fi;

   db=$1;
   key=$(echo -n "$2" | base64 -w 0);
   value=$3;
   if [ -z "$3" ]
   then
      value=$(base64 -w 0 <&0);
   else
      value=$(echo -n "$value" | base64 -w 0);
   fi

   if [ ! -f "$1" ]; then touch "$db"; fi;
   if [[ $(grep "^"$key"\ " $db) == "" ]]; then
      #Insert
      echo "$key $value" >> $db
   else
      #Replace. awk matches the key literally, so base64 containing
      #"/", "+" or "=" can not break a sed s/// expression.
      rewrite -v k="$key" -v v="$value" \
         'index($0, k " ") == 1 { print k " " v; next } { print }'
   fi;
}

# Remove record by key
delete () {
   if [[ "$1" == "--help" ]];
   then
      echo "Usage: db delete <database> <key>"
      exit 0
   elif [[ -z "$2" ]];
   then
      echo "No key provided"
      exit 3
   fi

   db=$1;
   key=$(echo -n "$2" | base64 -w 0);
   rewrite -v k="$key" 'index($0, k " ") == 1 { next } { print }'
}

help () {
   echo '
      Usage: db <get|list|last|put|delete> <database> [arguments...]

      db --help                        - Show this help message
      db <method> --help               - Show help message for a method
      db get <database> [key]          - Get value of record by key
      db list <database>               - Get all keys in database
      db last <database>               - Get the value of the last added record
      db put <database> [key] [?value] - Insert or update record.
      db delete <database> <key>       - Delete record by key'
   exit 0
}

# Start

if [[ -z "$1" || "$1" == "--help" ]];
then
   help
   exit 0
fi

if [[ "$1" =~ (get|list|last|put|delete) ]];
then
   if [[ -z "$2" ]];
   then
      echo "No database provided"
      exit 2
   else
      "$@"
   fi
else
   echo method "'$1'" not found
   help
   exit 1
fi
