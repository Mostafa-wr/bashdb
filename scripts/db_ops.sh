
#! /usr/bin/bash

# ==========================================
# RDBMS - DATABASE OPERATIONS
# ==========================================

# Create a new database directory.
# Arguments: $1 = database name
create_db() {
local db_name="$1"
if [[ ! "$db_name" =~ $IDENTIFIER_REGEX ]]
then
echo "invalid Data Base name"
return 1
fi

if [[ -e "$DB_ROOT/$db_name" ]]
then
echo "data base already exists"
return 1
fi

if mkdir "$DB_ROOT/$db_name"
then
echo "database '$db_name' created succesfully"
return 0
else
echo "Failed to create database"
return 1
fi
    
}

# List all existing databases.
# Arguments: None
list_dbs() {
    local dir
    local -a databases=()

    for dir in "$DB_ROOT"/*/
    do
        [[ -d "$dir" ]] || continue
        databases+=("$(basename "$dir")")
    done

    if [[ ${#databases[@]} -eq 0 ]]
    then
        echo "No databases found"
        return 0
    fi

    echo "Available databases:"
    printf '%s\n' "${databases[@]}"

    return 0
}

# Connect to an existing database.
# Arguments: none
# Updates CURRENT_DB_NAME on success.
connect_db() {
local db_name

	if ! read -r -p "Enter database name to connect: " db_name
	then
    		echo "Input cancelled"
    		return 1
	fi
	#check format
	if [[ ! "$db_name" =~ $IDENTIFIER_REGEX  ]]
	then  
		echo "Invalid Format "
		return 1	
	fi

	#check existance
	if [[ ! -d "$DB_ROOT/$db_name"  ]]
	then
		echo "Database not found"
		return 1
	fi

	CURRENT_DB_NAME="$db_name"
	echo "Connected successfully to '$CURRENT_DB_NAME'"
	return 0
}

# Delete an existing database directory.
# Arguments: none
drop_db() {

    local db_name
    local confirm

    if ! read -r -p "Enter database name to drop: " db_name
    then
        echo "Input cancelled"
        return 1
    fi

    # Check database name format
    if [[ ! "$db_name" =~ $IDENTIFIER_REGEX ]]
    then
        echo "Invalid database name"
        return 1
    fi

    # Check whether the database exists
    if [[ ! -d "$DB_ROOT/$db_name" ]]
    then
        echo "Database not found"
        return 1
    fi

    # Confirm deletion
    if ! read -r -p "Drop database '$db_name' and all its tables? (y/n): " confirm
    then
        echo "Input cancelled"
        return 1
    fi

    if [[ ! "$confirm" =~ ^[Yy]$ ]]
    then
        echo "Operation cancelled"
        return 0
    fi

    # Delete the database
    if rm -r -- "$DB_ROOT/$db_name"
    then
        if [[ "$CURRENT_DB_NAME" == "$db_name" ]]
        then
            CURRENT_DB_NAME=""
        fi

        echo "Database '$db_name' dropped successfully"
        return 0
    else
        echo "Failed to drop database"
        return 1
    fi
}

