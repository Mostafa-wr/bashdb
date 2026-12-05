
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
    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local dir
    local -a tables=()

    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "Error: No database connected"
        return 1
    fi

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Connected database not found"
        return 1
    fi

    for dir in "$db_path"/*/; do
        [[ -d "$dir" ]] || continue
        [[ -f "${dir}schema.meta" && -f "${dir}rows.data" ]] || continue
        tables+=("$(basename "$dir")")
    done

    if [[ ${#tables[@]} -eq 0 ]]; then
        echo "No tables found in '$CURRENT_DB_NAME'."
        return 0
    fi

    echo "Tables in '$CURRENT_DB_NAME':"
    printf '%s\n' "${tables[@]}"
    return 0
}

# Drop an existing table from the connected database.
# Arguments: $1 = table name (prompts if omitted)
drop_table() {
    local table_name="$1"
    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local table_path
    local dir other_table ref_constraints
    local -a referencing_tables=()

    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "Error: No database connected"
        return 1
    fi

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Connected database not found"
        return 1
    fi

    if [[ -z "$table_name" ]]; then
        if ! read -r -p "Enter table name to drop: " table_name; then
            echo "Input cancelled"
            return 1
        fi
    fi

    if [[ ! "$table_name" =~ $IDENTIFIER_REGEX ]]; then
        echo "Invalid table name"
        return 1
    fi

    table_path="$db_path/$table_name"

    if [[ ! -d "$table_path" || ! -f "$table_path/schema.meta" ]]; then
        echo "Table '$table_name' not found"
        return 1
    fi

    # Block drop if any other table references this table via a Foreign Key
    for dir in "$db_path"/*/; do
        [[ -d "$dir" && -f "${dir}schema.meta" ]] || continue
        other_table="$(basename "$dir")"
        [[ "$other_table" == "$table_name" ]] && continue

        while IFS="$META_DELIM" read -r _ _ ref_constraints || [[ -n "$ref_constraints" ]]; do
            if [[ ",$ref_constraints," == *",FK(${table_name}."* ]]; then
                referencing_tables+=("$other_table")
                break
            fi
        done < "${dir}schema.meta"
    done

    if [[ ${#referencing_tables[@]} -gt 0 ]]; then
        echo "Error: Cannot drop '$table_name'; referenced by Foreign Key in: ${referencing_tables[*]}"
        return 1
    fi

    if rm -r -- "$table_path"; then
        echo "Table '$table_name' dropped successfully."
        return 0
    else
        echo "Error: Failed to drop table '$table_name'."
        return 1
    fi
}

