
#! /usr/bin/bash

# ==========================================
# Database Menu 
# ==========================================
database_menu(){
PS3="Enter your choice: "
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
"List Table") list_tables ;;
"Drop Table") echo "Drop Table Coming soon";;
"Insert Into Table") echo "Insert Into Table Coming soon";;
"Update Table") echo "Update Table Coming soon";;
"Delete from Table") echo "Delete from Table Coming soon";;
"Select from Table")  select_from_table ;;
"Back to main menu")  break ;;
*) echo "invalid option";;
esac
done
}

