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

# Get column constraints (field 3 of schema.meta)
column_constraints() {
    local meta="$1" name="$2" c
    c=$(echo "$meta" | awk -F"$META_DELIM" -v col="$name" '$1 == col { print $3; exit }')
    [[ -n "$c" ]] && echo "$c"
}


select_from_table() {
    # Table and Join Identifiers
    local table1 table2 joined col1 col2 pos1 pos2 alias1 alias2 type1 type2
    # Metadata, Column selection and WHERE filter
    local meta meta1 meta2 cols c num ans where_col  where_type   
    local where_num="" is_num=0 op="" value=""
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
   if ! read -r -p "Enter Table Name: " table1
	then
    		echo "Input cancelled"
    		return 1
    fi
    
    if [[ -z "$table1" ]]; then
        return 0
    fi

    if ! table_exists "$table1"; then
        echo "Table doesn't exist."
        return 1
    fi
    meta1=$(cat "$(meta_path "$table1")") || return 1
    meta="$meta1"

    # ---------- STEP 2: Join (optional) ----------
    if ! read -r -p "Do you want to join tables (y/n): " joined
	    then
		    echo "Input cancelled"
		    return 1
    fi
    case "$joined" in
        [Yy])
            if ! read -r -p "Enter Table 2 Name: " table2
            	then
            		echo "Input cancelled"
		        return 1
            fi
            if [[ -z "$table2" ]]; then
                return 0
            fi

            if ! table_exists "$table2"; then
                echo "Table 2 doesn't exist."
                return 1
            fi
            meta2=$(cat "$(meta_path "$table2")") || return 1

            if [[ "$table1" == "$table2" ]]; then
                if ! read -r -p "Enter alias for T1 (default: ${table1}_1): " alias1
                	then
                                  echo "Input cancelled"
		        	  return 1
                		
                fi
                
                if ! read -r -p "Enter alias for T2 (default: ${table2}_2): " alias2
                	then
                		echo "Input cancelled"
                		return 1
                fi
                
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

            if ! read -r -p "Join column of $alias1: " col1 
            	then
            		echo "Input cancelled"
            		return 1
            fi
            
            if ! read -r -p "Join column of $alias2: " col2 
            	then
            		echo "Input cancelled"
            		return 1
            fi
            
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
if ! read -r -p "Columns (* for all, or comma separated): " cols
	then
		echo "Input cancelled"
		return 1
fi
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
if ! read -r -p "Add a WHERE condition? (y/n): " ans
	then 
		echo "Input cancelled"
		return 1
fi 
case "$ans" in
    [Yy])
        if ! read -r -p "  Column: " where_col
        	then
        		echo "Input cancelled"
        		return 1
        fi
        where_num=$(column_number "$meta" "$where_col") || { echo "Column '$where_col' not found."; return 1; }
        where_type=$(column_type "$meta" "$where_col")


        if ! read -r -p "  Operator (=, !=, >, <, >=, <=): " op
        	then
        		echo "Input cancelled"
        		return 1
        fi
        
        case "$op" in
            "=" | "!=" | ">" | "<" | ">=" | "<=") ;;
            *) echo "Invalid operator."; return 1 ;;
        esac

        if ! IFS= read -r -p "  Value: " value
	    then
		    echo "Input cancelled"
		    return 1
	fi

        # Validate the WHERE value
	if [[ -z "$value" ]]
		then
		    echo "Error: WHERE value cannot be NULL"
		    return 1
	fi

	if ! validate_type "$value" "$where_type"
		then
		    echo "Error: Invalid value for type '$where_type'"
		    return 1
	fi

	if [[ "$where_type" == "int" ]]
		then
		    is_num=1
	else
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
	set -o pipefail
    {
        # stage 1: the rows
        if [[ "$joined" =~ ^[Yy]$ ]]; then
            while IFS= read -r row1 || [[ -n "$row1" ]]; do
                [[ -z "$row1" ]] && continue
                key1=$(printf '%s\n' "$row1" | cut -d"$DATA_DELIM" -f"$pos1") || exit 1
                [[ -z "$key1" ]] && continue
                while IFS= read -r row2 || [[ -n "$row2" ]]; do
                    [[ -z "$row2" ]] && continue
                    key2=$(printf '%s\n' "$row2" | cut -d"$DATA_DELIM" -f"$pos2") || exit 1
                    if [[ "$key1" == "$key2" ]]; then
                        printf '%s\n' "$row1$DATA_DELIM$row2"
                    fi
                done < "$(data_path "$table2")" || exit 1
            done < "$(data_path "$table1")" || exit 1
        else
            cat "$(data_path "$table1")"
        fi
    } | {
        # stage 2: keep only rows that match the condition
	if [[ -n "$where_num" ]]
	then
	    WHERE_VALUE="$value" awk -F"$DATA_DELIM" \
		-v n="$where_num" \
		-v op="$op" \
		-v is_num="$is_num" '

		BEGIN {
		    v = ENVIRON["WHERE_VALUE"]
		}

		NF == 0 { next }

		{
		    if ($n == "") next

		    lhs = is_num ? ($n + 0) : ("" $n)
		    rhs = is_num ? (v + 0) : ("" v)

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
                line = ($(pick[1]) == "" ? "NULL" : $(pick[1]))
                for (i = 2; i <= count; i++) {
    			line = line OFS ($(pick[i]) == "" ? "NULL" : $(pick[i]))
		}
             print line
            }
            
           
        ' 
    }
) || {
    echo "Error: Failed to retrieve records"
    return 1
}

# ---------- STEP 6: show the result ----------
    header=$(IFS="$DATA_DELIM"; echo "${names[*]}")

    echo ""
    if [[ -z "$result" ]]; then
        echo "$header" | tr "$DATA_DELIM" '\t'
        echo "(no rows found)"
    else
        if command -v column >/dev/null 2>&1; then
            printf '%s\n%s\n' "$header" "$result" | column -t  -s "$DATA_DELIM" -o " | "
        else
            printf '%s\n%s\n' "$header" "$result" | tr "$DATA_DELIM" '\t'
        fi
        echo "($(printf '%s\n' "$result" | wc -l) rows)"
    fi
}


update_table() {
    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local table  set_col set_num set_type set_constraints
    local meta
    local conflict
    local  is_unique=0 new_val
    local ans confirm where_col where_num="" where_type is_num=0 op="" value=""
    local matched_count dir other_table child_col_num child_constraints old_val tmp_file
    local -a changed_vals=()
    local changed_text
     local child_meta
    
    # Check database connection
    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "Error: No database connected."
        return 1
    fi

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Connected database not found."
        return 1
    fi
    
    # ---------- STEP 1: Table selection ----------
    if ! read -r -p "Enter Table Name to update (press Enter to go back): " table
   	 then
   	 	echo "Input cancelled"
    		return 1
    fi
    
    if [[ -z "$table" ]]; then
        return 0
    fi

    if ! table_exists "$table"; then
        echo "Table '$table' doesn't exist."
        return 1
    fi

    if [[ ! -s "$(data_path "$table")" ]]; then
        echo "Table '$table' is empty. Nothing to update."
        return 0
    fi

    meta=$(cat "$(meta_path "$table")") || return 1
    
   # ---------- STEP 2: SET column and new value ----------
    if ! read -r -p "Column to update: " set_col
    	then
    		echo "Input cancelled"
    		return 1
    fi
    set_num=$(column_number "$meta" "$set_col") || { echo "Column '$set_col' not found."; return 1; }
    set_type=$(column_type "$meta" "$set_col")
    set_constraints=$(column_constraints "$meta" "$set_col")

    if ! IFS= read -r -p "New value for '$set_col' (leave empty for NULL): " new_val
	then
	    echo "Input cancelled"
	    return 1
   fi

    # Reject data delimiter inside value to prevent corrupting rows.data
    if [[ "$new_val" == *"$DATA_DELIM"* ]]; then
        echo "Error: Value cannot contain the delimiter '$DATA_DELIM'."
        return 1
    fi

    # Validate NOT NULL and PK constraints
	if ! check_not_null "$new_val" "$set_constraints"
	then
	    echo "Error: Column '$set_col' cannot be NULL"
	    return 1
	fi

    # Validate data type
	if ! validate_type "$new_val" "$set_type"
	then
	    echo "Error: Invalid value for type '$set_type'"
	    return 1
	fi

    # Track whether PK or UNIQUE rules apply
    if [[ ",$set_constraints," == *",PK,"* || ",$set_constraints," == *",UNIQUE,"* ]]; then
        is_unique=1
    fi

    # Validate outgoing Foreign Key
	if [[ ",$set_constraints," == *",FK("* ]]
	then
	    if ! check_fk_exists "$new_val" "$set_constraints"
	    then
		echo "Error: Foreign Key constraint violation"
		return 1
	    fi
	fi
	    
    # ---------- STEP 3: WHERE condition (optional, with safety prompt) ----------
    if ! read -r -p "Add a WHERE condition? (y/n): " ans 
    	then
    		echo "Input cancelled"
	        return 1
    fi
    case "$ans" in
        [Yy])
            if ! read -r -p "  Column: " where_col
            	then
            		echo "Input cancelled"
	    		return 1
            fi
            where_num=$(column_number "$meta" "$where_col") || { echo "Column '$where_col' not found."; return 1; }
            where_type=$(column_type "$meta" "$where_col")

            if ! read -r -p "  Operator (=, !=, >, <, >=, <=): " op
           	 then
           	 	echo "Input cancelled"
	    		return 1
            fi
            case "$op" in
                "=" | "!=" | ">" | "<" | ">=" | "<=") ;;
                *) echo "Invalid operator."; return 1 ;;
            esac

           if ! IFS= read -r -p "  Value: " value
		then
		    echo "Input cancelled"
		    return 1
           fi

            if [[ -z "$value" ]]
		then
		    echo "Error: WHERE value cannot be NULL"
		    return 1
	    fi

	    if ! validate_type "$value" "$where_type"
		then
		    echo "Error: Invalid value for type '$where_type'"
		    return 1
	    fi

	    if [[ "$where_type" == "int" ]]
		then
		    is_num=1
	   else
	    	is_num=0
	    fi
            ;;
        [Nn] | "")
            if ! read -r -p "No WHERE condition — update ALL rows in '$table'? (y/n): " confirm 
           	 then
           	 	echo "Input cancelled"
		    	return 1
            fi
            
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                echo "Update cancelled."
                return 0
            fi
            ;;
        *)
            echo "Invalid choice. Please enter 'y' or 'n'."
            return 1
            ;;
    esac
    
    # ---------- STEP 4: Pre-write integrity checks ----------
   # 4a. Count matching rows
matched_count=$(
    WHERE_VALUE="$value" awk -F"$DATA_DELIM" \
        -v wn="$where_num" \
        -v op="$op" \
        -v is_num="$is_num" '

        BEGIN {
            v = ENVIRON["WHERE_VALUE"]
        }

        function matches_where(lhs, rhs) {

            if (wn == "") return 1
            if ($wn == "") return 0

            lhs = is_num ? ($wn + 0) : ("" $wn)
            rhs = is_num ? (v + 0) : ("" v)

            return ((op == "="  && lhs == rhs) ||
                    (op == "!=" && lhs != rhs) ||
                    (op == ">"  && lhs >  rhs) ||
                    (op == "<"  && lhs <  rhs) ||
                    (op == ">=" && lhs >= rhs) ||
                    (op == "<=" && lhs <= rhs))
        }

        NF == 0 { next }

        matches_where() { count++ }

        END { print count + 0 }

    ' "$(data_path "$table")"
) || {
    echo "Error: Failed to count matching rows"
    return 1
}

    if [[ "$matched_count" -eq 0 ]]; then
        echo "No matching rows found. 0 rows updated."
        return 0
    fi
    
    # 4b. Check PK / UNIQUE collisions
    if [[ "$is_unique" -eq 1 && -n "$new_val" ]]; then
        if [[ "$matched_count" -gt 1 ]]; then
            echo "Error: Cannot assign '$new_val' to $matched_count rows on PK/UNIQUE column '$set_col'."
            return 1
        fi

           conflict=$(
        WHERE_VALUE="$value" NEW_VALUE="$new_val" \
        awk -F"$DATA_DELIM" \
            -v wn="$where_num" \
            -v op="$op" \
            -v is_num="$is_num" \
            -v sn="$set_num" '

            BEGIN {
                v = ENVIRON["WHERE_VALUE"]
                nv = ENVIRON["NEW_VALUE"]
            }

            function matches_where(lhs, rhs) {

                if (wn == "") return 1
                if ($wn == "") return 0

                lhs = is_num ? ($wn + 0) : ("" $wn)
                rhs = is_num ? (v + 0) : ("" v)

                return ((op == "="  && lhs == rhs) ||
                        (op == "!=" && lhs != rhs) ||
                        (op == ">"  && lhs >  rhs) ||
                        (op == "<"  && lhs <  rhs) ||
                        (op == ">=" && lhs >= rhs) ||
                        (op == "<=" && lhs <= rhs))
            }

            NF == 0 { next }

            !matches_where() && $sn != "" {
                if (("x" $sn) == ("x" nv)) {
                    print "conflict"
                    exit
                }
            }

        ' "$(data_path "$table")"
    ) || {
        echo "Error: Failed to check uniqueness"
        return 1
    }

    if [[ -n "$conflict" ]]
    then
        echo "Error: Duplicate value violates PK/UNIQUE constraint"
        return 1
    fi
fi
    
   # 4c. Check incoming Foreign Keys from child tables (RESTRICT)
    if [[ "$is_unique" -eq 1 ]]; then
        changed_vals=()
        changed_text=$(
		    WHERE_VALUE="$value" NEW_VALUE="$new_val" \
		    awk -F"$DATA_DELIM" \
			-v wn="$where_num" \
			-v op="$op" \
			-v is_num="$is_num" \
			-v sn="$set_num" '

			BEGIN {
			    v = ENVIRON["WHERE_VALUE"]
			    nv = ENVIRON["NEW_VALUE"]
			}

			function matches_where(lhs, rhs) {

			    if (wn == "") return 1
			    if ($wn == "") return 0

			    lhs = is_num ? ($wn + 0) : ("" $wn)
			    rhs = is_num ? (v + 0) : ("" v)

			    return ((op == "="  && lhs == rhs) ||
				    (op == "!=" && lhs != rhs) ||
				    (op == ">"  && lhs >  rhs) ||
				    (op == "<"  && lhs <  rhs) ||
				    (op == ">=" && lhs >= rhs) ||
				    (op == "<=" && lhs <= rhs))
			}

			NF == 0 { next }

			matches_where() && $sn != "" {
			    if (("x" $sn) != ("x" nv)) {
				print $sn
			    }
			}

		    ' "$(data_path "$table")"
		) || {
		    echo "Error: Failed to collect changed values"
		    return 1
		}

		changed_vals=()

		if [[ -n "$changed_text" ]]
		then
		    mapfile -t changed_vals <<< "$changed_text"
		fi

        if [[ ${#changed_vals[@]} -gt 0 ]]; then
            for dir in "$db_path"/*/; do
               [[ -d "$dir" && -f "${dir}schema.meta" ]] || continue
                other_table="$(basename "$dir")"
                [[ "$other_table" == "$table" ]] && continue
                
                if [[ ! -r "${dir}schema.meta" ||
		      ! -f "${dir}rows.data" ||
		      ! -r "${dir}rows.data" ]]
						then
						    echo "Error: Cannot inspect table '$other_table'"
						    return 1
		fi

		child_meta=$(cat "${dir}schema.meta") || return 1

                child_col_num=0
                while IFS="$META_DELIM" read -r _ _ child_constraints || [[ -n "$child_constraints" ]]; do
                    child_col_num=$((child_col_num + 1))
                    if [[ ",$child_constraints," == *",FK(${table}.${set_col}),"* ]]; then
                        for old_val in "${changed_vals[@]}"; do
                            conflict=$(
				    OLD_VALUE="$old_val" awk -F"$DATA_DELIM" \
					-v col="$child_col_num" '

					NF == 0 || $col == "" { next }

					{
					    if (("x" $col) ==("x" ENVIRON["OLD_VALUE"])){

						print "conflict"
						exit
					    }
						
					}

				    ' "${dir}rows.data"
				) || {
				    echo "Error: Failed to inspect foreign keys"
				    return 1
				}

				if [[ -n "$conflict" ]]
				then
				    echo "Error: Cannot update '$set_col' value '$old_val'; referenced by '$other_table'"
				    return 1
				fi
                            
                        done
                    fi
               done <<< "$child_meta"
            done
        fi
    fi

    # ---------- STEP 5: Apply update atomically ----------
    tmp_file=$(mktemp "$db_path/$table/.rows.tmp.XXXXXX") || {
        echo "Error: Failed to create temporary file."
        return 1
    }

	if WHERE_VALUE="$value" NEW_VALUE="$new_val" \
	    awk -F"$DATA_DELIM" -v OFS="$DATA_DELIM" \
		-v wn="$where_num" \
		-v op="$op" \
		-v is_num="$is_num" \
		-v sn="$set_num" '

		BEGIN {
		    v = ENVIRON["WHERE_VALUE"]
		    nv = ENVIRON["NEW_VALUE"]
		}

		function matches_where(lhs, rhs) {

		    if (wn == "") return 1
		    if ($wn == "") return 0

		    lhs = is_num ? ($wn + 0) : ("" $wn)
		    rhs = is_num ? (v + 0) : ("" v)

		    return ((op == "="  && lhs == rhs) ||
		            (op == "!=" && lhs != rhs) ||
		            (op == ">"  && lhs >  rhs) ||
		            (op == "<"  && lhs <  rhs) ||
		            (op == ">=" && lhs >= rhs) ||
		            (op == "<=" && lhs <= rhs))
		}

		NF == 0 { next }

		{
		    if (matches_where()) {
		        $sn = nv
		    }

		    print
		}

	    ' "$(data_path "$table")" > "$tmp_file"
	then
		    if ! mv -- "$tmp_file" "$(data_path "$table")"
			    then
				rm -f -- "$tmp_file"
				echo "Error: Failed to replace data file"
				return 1
		    fi

		    echo "Updated $matched_count row(s) in '$table'."
		    return 0
	else
		    rm -f -- "$tmp_file"
		    echo "Error: Failed to write updated rows."
		    return 1
	fi
}



delete_from_table() {
    local db_path="$DB_ROOT/$CURRENT_DB_NAME"
    local table 
    local meta
    local ans confirm where_col where_num="" where_type is_num=0 op="" value=""
    local matched_count dir other_table child_col_num child_constraints
    local fk_regex='FK\(([^.]+)\.([^)]+)\)'
    local ref_table ref_col parent_col_num 
    local conflict_val tmp_file
    local -a deleted_vals=()
    local deleted_text
    local child_meta

    # Check database connection
    if [[ -z "$CURRENT_DB_NAME" ]]; then
        echo "Error: No database connected."
        return 1
    fi

    if [[ ! -d "$db_path" ]]; then
        echo "Error: Connected database not found."
        return 1
    fi

    # ---------- STEP 1: Table selection ----------
    if ! read -r -p "Enter Table Name to delete from (press Enter to go back): " table
    	then
    		echo "Input cancelled"
   		return 1
    fi
    
    if [[ -z "$table" ]]; then
        return 0
    fi

    if ! table_exists "$table"; then
        echo "Table '$table' doesn't exist."
        return 1
    fi

    if [[ ! -s "$(data_path "$table")" ]]; then
        echo "Table '$table' is empty. Nothing to delete."
        return 0
    fi

    meta=$(cat "$(meta_path "$table")") || return 1
    
    # ---------- STEP 2: WHERE condition (optional, with safety prompt) ----------
    if ! read -r -p "Add a WHERE condition? (y/n): " ans
    	then
    		echo "Input cancelled"
    		return 1
    fi
    
    case "$ans" in
        [Yy])
            if ! read -r -p "  Column: " where_col
           	 then
           	 	echo "Input cancelled"
    			return 1
            fi
            
            where_num=$(column_number "$meta" "$where_col") || { echo "Column '$where_col' not found."; return 1; }
            where_type=$(column_type "$meta" "$where_col")

            if ! read -r -p "  Operator (=, !=, >, <, >=, <=): " op
            	then
            		echo "Input cancelled"
    			return 1
            fi
            
            case "$op" in
                "=" | "!=" | ">" | "<" | ">=" | "<=") ;;
                *) echo "Invalid operator."; return 1 ;;
            esac

           if ! IFS= read -r -p "  Value: " value
		then
		    echo "Input cancelled"
		    return 1
	   fi

            if [[ -z "$value" ]]
		then
		    echo "Error: WHERE value cannot be NULL"
		    return 1
	    fi

	     if ! validate_type "$value" "$where_type"
		then
		    echo "Error: Invalid value for type '$where_type'"
		    return 1
	     fi

	     if [[ "$where_type" == "int" ]]
		then
		    is_num=1
	     else
		    is_num=0
	     fi
            ;;
        [Nn] | "")
           if ! read -r -p "No WHERE condition — delete ALL rows in '$table'? (y/n): " confirm
		then
			    echo "Input cancelled"
			    return 1
	    fi
	    
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                echo "Delete cancelled."
                return 0
            fi
            ;;
        *)
            echo "Invalid choice. Please enter 'y' or 'n'."
            return 1
            ;;
    esac
    
    # ---------- STEP 3: Pre-delete checks ----------
    # 3a. Count matching rows
    matched_count=$(
    WHERE_VALUE="$value" awk -F"$DATA_DELIM" \
        -v wn="$where_num" \
        -v op="$op" \
        -v is_num="$is_num" '

        BEGIN {
            v = ENVIRON["WHERE_VALUE"]
        }

        function matches_where(lhs, rhs) {

            if (wn == "") return 1
            if ($wn == "") return 0

            lhs = is_num ? ($wn + 0) : ("" $wn)
            rhs = is_num ? (v + 0) : ("" v)

            return ((op == "="  && lhs == rhs) ||
                    (op == "!=" && lhs != rhs) ||
                    (op == ">"  && lhs >  rhs) ||
                    (op == "<"  && lhs <  rhs) ||
                    (op == ">=" && lhs >= rhs) ||
                    (op == "<=" && lhs <= rhs))
        }

        NF == 0 { next }

        matches_where() { count++ }

        END { print count + 0 }

    ' "$(data_path "$table")"
) || {
    echo "Error: Failed to count matching rows"
    return 1
}

    if [[ "$matched_count" -eq 0 ]]; then
        echo "No matching rows found. 0 rows deleted."
        return 0
    fi

    # 3b. Check incoming Foreign Keys from child tables (RESTRICT)
    for dir in "$db_path"/*/; do
        [[ -d "$dir" && -f "${dir}schema.meta" ]] || continue 
        other_table="$(basename "$dir")"
        [[ "$other_table" == "$table" ]] && continue
        if [[ ! -r "${dir}schema.meta" ||
	      ! -f "${dir}rows.data" ||
	      ! -r "${dir}rows.data" ]]
					then
					    echo "Error: Cannot inspect table '$other_table'"
					    return 1
	fi

	[[ -s "${dir}rows.data" ]] || continue

	child_meta=$(cat "${dir}schema.meta") || return 1

        child_col_num=0
        while IFS="$META_DELIM" read -r _ _ child_constraints || [[ -n "$child_constraints" ]]; do
            child_col_num=$((child_col_num + 1))

            if [[ "$child_constraints" =~ $fk_regex ]]; then
                ref_table="${BASH_REMATCH[1]}"
                ref_col="${BASH_REMATCH[2]}"
                [[ "$ref_table" == "$table" ]] || continue

               parent_col_num=$(column_number "$meta" "$ref_col") || {
			    echo "Error: Invalid referenced column '$ref_col'"
			    return 1
		}
                

                # Collect non-empty values of the referenced column from rows about to be deleted
                deleted_text=$(
		    WHERE_VALUE="$value" awk -F"$DATA_DELIM" \
			-v wn="$where_num" \
			-v op="$op" \
			-v is_num="$is_num" \
			-v pn="$parent_col_num" '

			BEGIN {
			    v = ENVIRON["WHERE_VALUE"]
			}

			function matches_where(lhs, rhs) {

			    if (wn == "") return 1
			    if ($wn == "") return 0

			    lhs = is_num ? ($wn + 0) : ("" $wn)
			    rhs = is_num ? (v + 0) : ("" v)

			    return ((op == "="  && lhs == rhs) ||
				    (op == "!=" && lhs != rhs) ||
				    (op == ">"  && lhs >  rhs) ||
				    (op == "<"  && lhs <  rhs) ||
				    (op == ">=" && lhs >= rhs) ||
				    (op == "<=" && lhs <= rhs))
			}

			NF == 0 { next }

			matches_where() && $pn != "" {
			    print $pn
			}

		    ' "$(data_path "$table")"
		) || {
		    echo "Error: Failed to collect deleted values"
		    return 1
		}

		deleted_vals=()

		if [[ -n "$deleted_text" ]]
		then
		    mapfile -t deleted_vals <<< "$deleted_text"
		fi

                [[ ${#deleted_vals[@]} -eq 0 ]] && continue

                # Single-pass lookup: load values to delete into del_keys[], then scan child rows.data
                conflict_val=$(
		    awk -F"$DATA_DELIM" \
			-v col="$child_col_num" '

			NR == FNR {
			    del_keys["x" $0] = 1
			    next
			}

			NF == 0 || $col == "" { next }

			{
			    if (("x" $col) in del_keys) {
				print $col
				exit
			    }
			}

		    ' <(printf '%s\n' "${deleted_vals[@]}") \
		      "${dir}rows.data"
		) || {
		    echo "Error: Failed to inspect foreign keys"
		    return 1
		}

		if [[ -n "$conflict_val" ]]
		then
		    echo "Error: Cannot delete row(s); value '$conflict_val' is referenced by '$other_table'"
		    return 1
		fi
            fi
       done <<< "$child_meta"
    done
    
    
    # ---------- STEP 4: Apply deletion atomically ----------
    tmp_file=$(mktemp "$db_path/$table/.rows.tmp.XXXXXX") || {
        echo "Error: Failed to create temporary file."
        return 1
    }

    if WHERE_VALUE="$value" awk -F"$DATA_DELIM" \
    -v wn="$where_num" \
    -v op="$op" \
    -v is_num="$is_num" '

    BEGIN {
        v = ENVIRON["WHERE_VALUE"]
    }

    function matches_where(lhs, rhs) {

        if (wn == "") return 1
        if ($wn == "") return 0

        lhs = is_num ? ($wn + 0) : ("" $wn)
        rhs = is_num ? (v + 0) : ("" v)

        return ((op == "="  && lhs == rhs) ||
                (op == "!=" && lhs != rhs) ||
                (op == ">"  && lhs >  rhs) ||
                (op == "<"  && lhs <  rhs) ||
                (op == ">=" && lhs >= rhs) ||
                (op == "<=" && lhs <= rhs))
    }

    NF == 0 { next }

    !matches_where() {
        print
    }

	' "$(data_path "$table")" > "$tmp_file"
then
    if ! mv -- "$tmp_file" "$(data_path "$table")"
    then
        rm -f -- "$tmp_file"
        echo "Error: Failed to replace data file"
        return 1
    fi

    echo "Deleted $matched_count row(s) from '$table'."
    return 0
else
    rm -f -- "$tmp_file"
    echo "Error: Failed to write remaining rows."
    return 1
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

	done < "$schema_file" || return 1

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
