#!/usr/bin/bash

# ==========================================
# Database Menu
# ==========================================

database_menu() {

    local option table_name
    local PS3="Enter your choice: "

    select option in \
        "Create Table" \
        "List Table" \
        "Drop Table" \
        "Insert Into Table" \
        "Update Table" \
        "Delete from Table" \
        "Select from Table" \
        "Back to main menu"
    do
        case "$option" in

            "Create Table")
                if ! read -r -p "Enter table name: " table_name
                then
                    echo "Input cancelled"
                    continue
                fi

                create_table "$table_name"
                ;;

            "List Table")
                list_tables
                ;;

            "Drop Table")
                drop_table
                ;;

            "Insert Into Table")
                if ! read -r -p "Enter table name: " table_name
                then
                    echo "Input cancelled"
                    continue
                fi

                insert_into_table "$table_name"
                ;;

            "Update Table")
                update_table
                ;;

            "Delete from Table")
                delete_from_table
                ;;

            "Select from Table")
                select_from_table
                ;;

            "Back to main menu")
                break
                ;;

            *)
                echo "Invalid choice. Try again."
                ;;
        esac
    done
}
