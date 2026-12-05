#!/usr/bin/bash

# ==========================================
# RDBMS - TABLE OPERATIONS (DML)
# ==========================================
# Helper functions

# Get data_file and meta file paths
data_path() { echo "$DB_ROOT/$CURRENT_DB_NAME/$1/rows.data"; }
meta_path() { echo "$DB_ROOT/$CURRENT_DB_NAME/$1/schema.meta"; }

# Check existence of table and meta_file
table_exists() {
    [[ "$1" =~ $IDENTIFIER_REGEX ]] &&
    [[ -f "$(data_path "$1")" && -r "$(data_path "$1")" ]] &&
    [[ -f "$(meta_path "$1")" && -r "$(meta_path "$1")" ]]
}

# Get column number
column_number() {
    local meta="$1" name="$2" n
    n=$(echo "$meta" | awk -F"$META_DELIM" -v c="$name" '$1 == c { print NR; exit }')
    [[ -n "$n" ]] && echo "$n"
}

# Get column type
column_type() {
    local meta="$1" name="$2" n
    n=$(echo "$meta" | awk -F"$META_DELIM" -v c="$name" '$1 == c { print $2; exit }')
    [[ -n "$n" ]] && echo "$n"
}

select_from_table() {
    # Table and Join Identifiers
    local table1 table2 joined col1 col2 pos1 pos2 alias1 alias2 type1 type2
    # Metadata, Column selection and WHERE filter
    local meta meta1 meta2 cols c num ans where_col where_num where_type is_num op value
    # Join loop and pipeline display
    local row1 row2 key1 key2 result header i
    # Indexed arrays
    local names=() numbers=()

    # Double Check database connection
    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "Database is not connected."
        return 1
    fi
   
    if [[ ! -d "$DB_ROOT/$CURRENT_DB_NAME" ]]; then
        echo "Error: Connected database not found."
        return 1
    fi

    # ---------- STEP 1: Table selection ----------
    read -r -p "Enter Table Name (press Enter to go back): " table1
    if [[ -z "$table1" ]]; then
        return 0
    fi

    if ! table_exists "$table1"; then
        echo "Table doesn't exist."
        return 1
    fi
    meta1=$(cat "$(meta_path "$table1")")
    meta="$meta1"

    # ---------- STEP 2: Join (optional) ----------
    read -r -p "Do you want to join tables (y/n): " joined
    case "$joined" in
        [Yy])
            read -r -p "Enter Table 2 Name: " table2
            if [[ -z "$table2" ]]; then
                return 0
            fi

            if ! table_exists "$table2"; then
                echo "Table 2 doesn't exist."
                return 1
            fi
            meta2=$(cat "$(meta_path "$table2")")

            if [[ "$table1" == "$table2" ]]; then
                read -r -p "Enter alias for T1 (default: ${table1}_1): " alias1
                read -r -p "Enter alias for T2 (default: ${table2}_2): " alias2
                alias1="${alias1:-${table1}_1}"
                alias2="${alias2:-${table2}_2}"

                if [[ ! "$alias1" =~ $IDENTIFIER_REGEX || ! "$alias2" =~ $IDENTIFIER_REGEX ]]; then
                    echo "Invalid alias format."
                    return 1
                fi

		        if [[ "$alias1" == "$alias2" ]]; then
		            echo "Aliases must be different."
		            return 1
		        fi
            else
                alias1="$table1"
                alias2="$table2"
            fi

            read -r -p "Join column of $alias1: " col1
            read -r -p "Join column of $alias2: " col2
            pos1=$(column_number "$meta1" "$col1") || { echo "Column '$col1' not found."; return 1; }
            pos2=$(column_number "$meta2" "$col2") || { echo "Column '$col2' not found."; return 1; }

            type1=$(column_type "$meta1" "$col1")
            type2=$(column_type "$meta2" "$col2")
            if [[ "${type1,,}" != "${type2,,}" ]]; then
                echo "Incompatible types ('$type1' vs '$type2')."
                return 1
            fi

            meta=$( { echo "$meta1" | sed "s/^/$alias1./"; echo "$meta2" | sed "s/^/$alias2./"; } )
            echo "Note: now enter columns using alias (example: $alias1.$col1)"
            ;;
        [Nn] | "")
            ;;
        *)
            echo "Invalid choice."
            return 1
            ;;
    esac
# ---------- STEP 3: which columns? ----------
read -r -p "Columns (* for all, or comma separated): " cols
cols="${cols// /}" 
if [[ -z "$cols" || "$cols" == "*" ]]; then
    mapfile -t names < <(echo "$meta" | cut -d"$META_DELIM" -f1)
    for ((i = 1; i <= ${#names[@]}; i++)); do
        numbers+=("$i")
    done
else
    IFS=',' read -ra names <<< "$cols"
    for c in "${names[@]}"; do
        num=$(column_number "$meta" "$c") || { echo "Column '$c'not found."; return 1; }
        numbers+=("$num")
    done
fi
# ---------- STEP 4: where? (optional, ONE condition) ----------
read -r -p "Add a WHERE condition? (y/n): " ans
case "$ans" in
    [Yy])
        read -r -p "  Column: " where_col
        where_num=$(column_number "$meta" "$where_col") || { echo "Column '$where_col' not found."; return 1; }
        where_type=$(column_type "$meta" "$where_col")

        # use while loop or select case 
        read -r -p "  Operator (=, !=, >, <, >=, <=): " op
        case "$op" in
            "=" | "!=" | ">" | "<" | ">=" | "<=") ;;
            *) echo "Invalid operator."; return 1 ;;
        esac

        read -r -p "  Value: " value

        if [[ "${where_type,,}" == "int" ]]; then
            if [[ ! "$value" =~ ^-?[0-9]+$ ]]; then
                echo "Invalid integer value for column '$where_col'."
                return 1
            fi
            is_num=1
        else
        	if [[ ${#value} -ge 2 && ( "$value" == \'*\' || "$value" == \"*\" ) ]]; then
                value="${value:1:${#value}-2}"
            fi
            is_num=0
        fi
        ;;
    [Nn] | "")
        # No WHERE filter; where_num stays empty
        ;;
    *)
        echo "Invalid choice. Please enter 'y' or 'n'."
        return 1
        ;;
esac
# ---------- STEP 5: get the rows, filter them, pick the columns ----------
result=$(
    {
        # stage 1: the rows
        if [[ "$joined" =~ ^[Yy]$ ]]; then
            while IFS= read -r row1 || [[ -n "$row1" ]]; do
                [[ -z "$row1" ]] && continue
                key1=$(echo "$row1" | cut -d"$DATA_DELIM" -f"$pos1")
                [[ -z "$key1" ]] && continue
                while IFS= read -r row2 || [[ -n "$row2" ]]; do
                    [[ -z "$row2" ]] && continue
                    key2=$(echo "$row2" | cut -d"$DATA_DELIM" -f"$pos2")
                    if [[ "$key1" == "$key2" ]]; then
                        echo "$row1$DATA_DELIM$row2"
                    fi
                done < "$(data_path "$table2")"
            done < "$(data_path "$table1")"
        else
            cat "$(data_path "$table1")"
        fi
    } | {
        # stage 2: keep only rows that match the condition
        if [[ -n "$where_num" ]]; then
            awk -F"$DATA_DELIM" -v n="$where_num" -v op="$op" -v v="$value" -v is_num="$is_num" '
                NF == 0 { next }
                {
                    if (is_num && $n == "") next
		    lhs = is_num ? ($n + 0) : ("" $n)
		    rhs = is_num ? (v + 0)  : ("" v)
                    if ((op == "="  && lhs == rhs) ||
                        (op == "!=" && lhs != rhs) ||
                        (op == ">"  && lhs >  rhs) ||
                        (op == "<"  && lhs <  rhs) ||
                        (op == ">=" && lhs >= rhs) ||
                        (op == "<=" && lhs <= rhs)) {
                        print
                    }
                }
            '
        else
            cat
        fi
    } | {
        # stage 3: print only the chosen columns, in the chosen order
        awk -F"$DATA_DELIM" -v OFS="$DATA_DELIM" -v cols="${numbers[*]}" '
            BEGIN { count = split(cols, pick, " ") }
            NF == 0 { next }
            {
                line = $(pick[1])
                for (i = 2; i <= count; i++) line = line OFS $(pick[i])
                print line
            }
        '
    }
)

# ---------- STEP 6: show the result ----------
    header=$(IFS="$DATA_DELIM"; echo "${names[*]}")

    echo ""
    if [[ -z "$result" ]]; then
        echo "$header" | tr "$DATA_DELIM" '\t'
        echo "(no rows found)"
    else
        if command -v column >/dev/null 2>&1; then
            printf '%s\n%s\n' "$header" "$result" | column -t -n -s "$DATA_DELIM" -o " | "
        else
            printf '%s\n%s\n' "$header" "$result" | tr "$DATA_DELIM" '\t'
        fi
        echo "($(printf '%s\n' "$result" | wc -l) rows)"
    fi
}









insert_into_table() {

	local table_name="$1"
	local schema_file
	local data_file
	local column_name
	local column_type
	local constraints
	
	local -a column_names=()
	local -a column_types=()
	local -a column_constraints=()
	local i
	local value
 	local -a values=()
 	local record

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
    
    # Check if the table exists
	if ! table_exists "$table_name"
	then
		echo "Error: Invalid table or table not found"
		return 1
	fi


	schema_file=$(meta_path "$table_name")
	data_file=$(data_path "$table_name")

	# Check if the data file is writable
	if [[ ! -w "$data_file" ]]
	then
    		echo "Error: Cannot write to table"
    		return 1
	fi
	# Read table metadata
	while IFS="$META_DELIM" read -r column_name column_type constraints
	do
    		column_names+=("$column_name")
    		column_types+=("$column_type")
    		column_constraints+=("$constraints")

	done < "$schema_file"

	if [[ ${#column_names[@]} -eq 0 ]]
	then
    		echo "Error: Table schema is empty"
    		return 1
	fi
	
	# Collect column values
	for ((i=0; i<${#column_names[@]}; i++))
	do
    		column_name="${column_names[$i]}"
    		column_type="${column_types[$i]}"
    		constraints="${column_constraints[$i]}"

    		while true
   	 	do
        		if ! IFS= read -r -p "Enter $column_name ($column_type) [$constraints]: " value
        		then
            			echo "Input cancelled"
            			return 1
       			fi

        		# Validate storage format
        		if [[ "$value" == *"$DATA_DELIM"* ]]
        		then
            			echo "Error: Value cannot contain '$DATA_DELIM'"
            		continue
        		fi
        		
        		# Validate NOT NULL constraint
    			if ! check_not_null "$value" "$constraints"
    			then
        		echo "Error: Column '$column_name' cannot be NULL"
        		continue
    			fi

    			# Validate data type
    			if ! validate_type "$value" "$column_type"
    			then
        			echo "Error: Invalid value for type '$column_type'"
        			continue
    			fi
    			
    			# Validate PK and UNIQUE constraints
			if [[ ",$constraints," == *,PK,* ||",$constraints," == *,UNIQUE,* ]]
			then
    				if ! check_unique "$value" "$data_file" "$((i+1))"
    				then
        				echo "Error: Column '$column_name' must contain unique values"
        				continue
    				fi
			fi
			
			
			# Validate Foreign Key constraint
			if [[ ",$constraints," == *",FK("* ]]
			then
    				if ! check_fk_exists "$value" "$constraints"
    					then
        				echo "Error: Foreign Key value does not exist in the referenced table"
        				continue
    				fi
			fi

        		values+=("$value")
        		break
    		done
	done
	
	# Construct the record
	record=$(IFS="$DATA_DELIM"; printf '%s' "${values[*]}")
	
	# Insert the record into the table
	if ! printf '%s\n' "$record" >> "$data_file"
	then
    		echo "Error: Failed to insert record"
    		return 1
	fi

	echo "Record inserted successfully"
	return 0
	

}
