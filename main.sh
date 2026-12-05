#! /usr/bin/bash
##absolute path of the project
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || exit 1

##load the config

source "$SCRIPT_DIR/config.sh" || exit 1
source "$SCRIPT_DIR/scripts/db_ops.sh" || exit 1
source "$SCRIPT_DIR/scripts/menu.sh" || exit 1
source "$SCRIPT_DIR/scripts/ddl_ops.sh" || exit 1
source "$SCRIPT_DIR/scripts/dml_ops.sh" || exit 1
source "$SCRIPT_DIR/scripts/validation.sh" || exit 1


CURRENT_DB_NAME=""
##check if the database dir exists if not create it 
mkdir -p -- "$DB_ROOT" || exit 1

main_menu() {

     local option db_name


     PS3="Enter your choice: "
    echo "================================"
    echo "          BASH RDBMS"
    echo "================================"

    select option in \
        "Create Database" \
        "List Databases" \
        "Connect to Database" \
        "Drop Database" \
        "Exit"
    do
        case "$option" in

            "Create Database")
    		if ! read -r -p "Enter database name: " db_name
    		then
       			echo "Input cancelled"
       			continue
    		fi

    		create_db "$db_name"
    		;;

            "List Databases")
                ##echo "List Databases - Coming Soon"
                list_dbs
                ;;

            "Connect to Database")
                #echo "Connect to Database - Coming Soon"
                if connect_db
                then
                	database_menu
                	CURRENT_DB_NAME=""
                fi
                
                ;;

            "Drop Database")
                #echo "Drop Database - Coming Soon"
                drop_db
                ;;

            "Exit")
                echo "Goodbye!"
                break
                ;;

            *)
                echo "Invalid choice. Try again."
                ;;
        esac
        REPLY=""

        echo ""
    done
}
main_menu


