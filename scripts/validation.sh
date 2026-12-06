
#!/usr/bin/bash

# ==========================================
# RDBMS - CONSTRAINT VALIDATION
# ==========================================

# Check whether a value matches its data type

validate_type() {

    local value="$1"
    local data_type="$2"

    case "$data_type" in
        "int")
    # Allow NULL
    if [[ -z "$value" ]]
    then
        return 0
    fi

    # Validate integer format
    if [[ ! "$value" =~ ^(0|-?[1-9][0-9]*)$ ]]
    then
        return 1
    fi

    # Prevent arithmetic overflow
    if [[ ${#value} -gt 11 ]]
    then
        return 1
    fi

    # Enforce signed 32-bit integer range
    if (( value < -2147483648 || value > 2147483647 ))
    then
        return 1
    fi

    return 0
    ;;

        "string")
            return 0
            ;;

        *)
            return 1
            ;;
    esac
}

check_not_null() {

    local value="$1"
    local constraints="$2"

    if [[ ",$constraints," == *,PK,* ||
          ",$constraints," == *,NOT_NULL,* ]]
    then
        if [[ -z "$value" ]]
        then
            return 1
        fi
    fi

    return 0
}

check_unique() {

    local value="$1"
    local data_file="$2"
    local column_position="$3"
    local row
    local existing_value

    # Multiple NULL values are allowed
    if [[ -z "$value" ]]
    then
        return 0
    fi

    # Check existing records
    while IFS= read -r row || [[ -n "$row" ]]
    do
       existing_value=$(printf '%s\n' "$row" | cut -d"$DATA_DELIM" -f"$column_position") || return 1

        if [[ "$existing_value" == "$value" ]]
        then
            return 1
        fi

    done < "$data_file" || return 1

    return 0
}


check_fk_exists() {

    local value="$1"
    local constraints="$2"

    local referenced_table
    local referenced_column
    local referenced_meta
    local referenced_data_file
    local column_position
    local row
    local existing_value

    # NULL values are allowed
    if [[ -z "$value" ]]
    then
        return 0
    fi

    # Extract the referenced table and column
    local fk_regex='FK\(([a-zA-Z_][a-zA-Z0-9_]*)\.([a-zA-Z_][a-zA-Z0-9_]*)\)'

    if [[ "$constraints" =~ $fk_regex ]]
    then
        referenced_table="${BASH_REMATCH[1]}"
        referenced_column="${BASH_REMATCH[2]}"
    else
        return 1
    fi

    # Check if the referenced table exists
    if ! table_exists "$referenced_table"
    then
        return 1
    fi

    # Get the referenced table metadata and data file
    referenced_meta=$(cat "$(meta_path "$referenced_table")") || return 1
    referenced_data_file=$(data_path "$referenced_table")

    # Get the referenced column position
    column_position=$(column_number "$referenced_meta" "$referenced_column") || return 1

    # Search for the referenced value
    while IFS= read -r row || [[ -n "$row" ]]
    do
        existing_value=$(printf '%s\n' "$row" | cut -d"$DATA_DELIM" -f"$column_position") || return 1

        if [[ "$existing_value" == "$value" ]]
        then
            return 0
        fi

    done < "$referenced_data_file"

    return 1
}
