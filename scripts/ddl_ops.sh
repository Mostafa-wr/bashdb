
#!/usr/bin/bash

# ==========================================
# RDBMS - TABLE OPERATIONS (DDL)
# ==========================================

# Create a new table in the connected database.
# Arguments: $1 = table name
# Responsible for column names, data types, and primary key.
create_table() {
    :
}

# List all tables in the connected database.
# Arguments: None
list_tables() {
    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "No database connected."
        return 1
    fi

    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local tables

    # ls ignores dotfiles, so .<table>.meta files are hidden automatically
    tables=$(ls -1 "$db_path" 2>/dev/null)

    if [[ -z "$tables" ]]; then
        echo "No tables found in '$CURRENT_DB_NAME'."
        return 0
    fi

    echo "Tables in '$CURRENT_DB_NAME':"
    echo "$tables"
}

# Drop an existing table from the connected database.
# Arguments: $1 = table name
drop_table() {
	:
}

