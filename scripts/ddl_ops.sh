
#!/usr/bin/bash

# ==========================================
# RDBMS - TABLE OPERATIONS (DDL)
# ==========================================

# Create a new table in the connected database.
# Arguments: $1 = table name
# Responsible for column names, data types, and primary key.
ask_yes_no() {
    local prompt="$1"
    local answer

    while true
    do
        if ! read -r -p "$prompt (y/n): " answer
        then
            return 1
        fi

        case "$answer" in
            y|Y)
                echo "y"
                return 0
                ;;
            n|N)
                echo "n"
                return 0
                ;;
            *)
                echo "Invalid choice. Enter y or n." >&2
                continue
                ;;
        esac
    done
}

create_table() {

    local table_name="$1"
    local duplicate
    local column_type
    local existing_name
    local -a column_names=()
    local -a column_types=()
    local i
    local column_name
    local primary_key=""
    local -a column_constraints=()
    local constraints
    local answer
    local -a available_tables=()
    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local dir
    local referenced_table
    local referenced_column
    local schema_path
    local ref_name
    local ref_type
    local ref_constraints
    local -a eligible_columns=()

    # Check if a database is connected
    if [[ -z "$CURRENT_DB_NAME" ]]
    then
        echo "Error: No database connected"
        return 1
    fi

    # Check if the connected database exists
    if [[ ! -d "$DB_ROOT/$CURRENT_DB_NAME" ]]
    then
        echo "Error: Connected database not found"
        return 1
    fi

    # Validate table name
    if [[ ! "$table_name" =~ $IDENTIFIER_REGEX ]]
    then
        echo "invalid table name"
        return 1
    fi

    local table_path="$DB_ROOT/$CURRENT_DB_NAME/$table_name"

    # Check if table already exists
    if [[ -e "$table_path" ]]
    then
        echo "table  already exists"
        return 1
    fi

    local col_count

    if ! read -r -p "Enter number of columns: " col_count
    then
        echo "Input cancelled"
        return 1
    fi

    if [[ ! "$col_count" =~ ^[1-9][0-9]*$ ]]
    then
        echo "invalid number of columns"
        return 1
    fi

    if [[ ${#col_count} -gt 3 || "$col_count" -gt 100 ]]
    then
        echo "Error: Maximum number of columns is 100."
        return 1
    fi

    for ((i=1; i<=col_count; i++))
    do
        while true
        do
            duplicate=0

            if ! read -r -p "Enter column $i name: " column_name
            then
                echo "Input cancelled"
                return 1
            fi

            if [[ ! "$column_name" =~ $IDENTIFIER_REGEX ]]
            then
                echo "Invalid column name. Try again."
                continue
            fi

            for existing_name in "${column_names[@]}"
            do
                if [[ "$existing_name" == "$column_name" ]]
                then
                    echo "column name is taken try another name"
                    duplicate=1
                    break
                fi
            done

            if [[ $duplicate == 0 ]]
            then
                column_names+=("$column_name")
                break
            else
                continue
            fi
        done

        while true
        do
            if ! read -r -p "Enter column $i type (int/string): " column_type
            then
                echo "Input cancelled"
                return 1
            fi

            if [[ "$column_type" != "int" && "$column_type" != "string" ]]
            then
                echo "Invalid data type. Choose int or string."
                continue
            fi

            column_types+=("$column_type")
            break
        done

        echo "Column $i accepted: $column_name ($column_type)"
    done

    local PS3="Choose Primary Key: "

    echo "Select Primary Key column:"

    select primary_key in "${column_names[@]}"
    do
        if [[ -z "$primary_key" ]]
        then
            echo "Invalid choice. Try again."
            continue
        fi

        echo "Primary Key selected: $primary_key"
        break
    done

    if [[ -z "$primary_key" ]]
    then
        echo "Primary Key selection cancelled"
        return 1
    fi

    for column_name in "${column_names[@]}"
    do
        constraints=""

        # Primary Key already implies NOT NULL and UNIQUE
        if [[ "$column_name" == "$primary_key" ]]
        then
            column_constraints+=("PK")
            continue
        fi

        # NOT NULL constraint
        if ! answer=$(ask_yes_no "Add NOT NULL to $column_name?")
        then
            echo "Input cancelled"
            return 1
        fi

        if [[ "$answer" == "y" ]]
        then
            constraints="NOT_NULL"
        fi

        # UNIQUE constraint
        if ! answer=$(ask_yes_no "Add UNIQUE to $column_name?")
        then
            echo "Input cancelled"
            return 1
        fi

        if [[ "$answer" == "y" ]]
        then
            if [[ -n "$constraints" ]]
            then
                constraints+=","
            fi

            constraints+="UNIQUE"
        fi

        if [[ -z "$constraints" ]]
        then
            constraints="-"
        fi

        column_constraints+=("$constraints")
    done

    # Collect existing tables
    for dir in "$db_path"/*/
    do
        if [[ ! -d "$dir" ]]
        then
            continue
        fi

        if [[ ! -f "$dir/schema.meta" || ! -f "$dir/rows.data" ]]
        then
            continue
        fi

        available_tables+=("$(basename "$dir")")
    done

    # Foreign Key configuration
    if [[ ${#available_tables[@]} -gt 0 ]]
    then
        for ((i=0; i<col_count; i++))
        do
            column_name="${column_names[$i]}"
            column_type="${column_types[$i]}"

            if ! answer=$(ask_yes_no "Add Foreign Key to $column_name?")
            then
                echo "Input cancelled"
                return 1
            fi

            if [[ "$answer" == "n" ]]
            then
                continue
            fi

            while true
            do
                referenced_table=""
                PS3="Choose referenced table: "

                echo "Select referenced table for $column_name:"

                select referenced_table in "${available_tables[@]}" "Skip Foreign Key"
                do
                    if [[ -z "$referenced_table" ]]
                    then
                        echo "Invalid choice. Try again."
                        continue
                    fi

                    break
                done

                if [[ -z "$referenced_table" ]]
                then
                    echo "Table selection cancelled"
                    return 1
                fi

                if [[ "$referenced_table" == "Skip Foreign Key" ]]
                then
                    echo "Foreign Key skipped for $column_name."
                    continue 2
                fi

                schema_path="$db_path/$referenced_table/schema.meta"

                if [[ ! -f "$schema_path" || ! -r "$schema_path" ]]
                then
                    echo "Error: Cannot read referenced table schema."
                    return 1
                fi

                eligible_columns=()

                while IFS="$META_DELIM" read -r ref_name ref_type ref_constraints
                do
                    if [[ "$ref_type" != "$column_type" ]]
                    then
                        continue
                    fi

                    if [[ ",$ref_constraints," == *,PK,* ||
                          ",$ref_constraints," == *,UNIQUE,* ]]
                    then
                        eligible_columns+=("$ref_name")
                    fi
                done < "$schema_path"

                if [[ ${#eligible_columns[@]} -eq 0 ]]
                then
                    echo "No compatible columns found in $referenced_table."
                    echo "Please select another table."
                    continue
                fi

                break
            done

            referenced_column=""
            PS3="Choose referenced column: "

            echo "Select referenced column from $referenced_table:"

            select referenced_column in "${eligible_columns[@]}"
            do
                if [[ -z "$referenced_column" ]]
                then
                    echo "Invalid choice. Try again."
                    continue
                fi

                break
            done

            if [[ -z "$referenced_column" ]]
            then
                echo "Column selection cancelled"
                return 1
            fi

            if [[ "${column_constraints[$i]}" == "-" ]]
            then
                column_constraints[$i]="FK($referenced_table.$referenced_column)"
            else
                column_constraints[$i]+=",FK($referenced_table.$referenced_column)"
            fi

            echo "Foreign Key: $table_name.$column_name -> $referenced_table.$referenced_column"
        done
    else
        echo "No existing tables available for Foreign Keys."
    fi

    # Create table directory
    if ! mkdir -- "$table_path"
    then
        echo "Error: Failed to create table directory."
        return 1
    fi

    # Write table metadata
    for ((i=0; i<col_count; i++))
    do
        if ! printf '%s\n' "${column_names[$i]}${META_DELIM}${column_types[$i]}${META_DELIM}${column_constraints[$i]}" >> "$table_path/schema.meta"
        then
            echo "Error: Failed to write table metadata."
            rm -f -- "$table_path/schema.meta"
            rmdir -- "$table_path"
            return 1
        fi
    done

    # Create empty data file
    if ! touch -- "$table_path/rows.data"
    then
        echo "Error: Failed to create data file."
        rm -f -- "$table_path/schema.meta" "$table_path/rows.data"
        rmdir -- "$table_path"
        return 1
    fi

    echo "Table '$table_name' created successfully."
    return 0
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
    local confirm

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
        
        
        
        if [[ ! -r "${dir}schema.meta" ]]
	then
    		echo "Error: Cannot read schema of '$other_table'."
    		return 1
	fi
        

        while IFS="$META_DELIM" read -r _ _ ref_constraints || [[ -n "$ref_constraints" ]]; do
            if [[ ",$ref_constraints," == *",FK(${table_name}."* ]]; then
                referencing_tables+=("$other_table")
                break
            fi
        done < "${dir}schema.meta" || return 1
    done

    if [[ ${#referencing_tables[@]} -gt 0 ]]; then
        echo "Error: Cannot drop '$table_name'; referenced by Foreign Key in: ${referencing_tables[*]}"
        return 1
    fi

    if ! read -r -p "Drop table '$table_name' and all its records? (y/n): " confirm
    then
    	echo "Input cancelled"
    	return 1
    fi

    if [[ ! "$confirm" =~ ^[Yy]$ ]]
    then
    	echo "Operation cancelled"
    	return 0
    fi

    if rm -r -- "$table_path"; then
        echo "Table '$table_name' dropped successfully."
        return 0
    else
        echo "Error: Failed to drop table '$table_name'."
        return 1
    fi
    
}

