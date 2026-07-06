# UserGroupList
This is a SAS program created for system administrators of the SAS Viya4 environment on HMS.

## Description

This is a SAS program that creates an Excel file containing user and group information in SAS Viya, which is managed by HMS.
The program compares the TLA and ID identified by the system to distinguish between end users and other SAS administrators.

## Usage
The program runs without any changes.
The program obtains the 3-letter TLA that identifies the environment variable `SAS_K8S_NAMESPACE`.
If you need to change the name of the output Excel file or the output directory, please modify the values of the following two macro variables.

```
%let DIR=/tmp;			/* Output directory. */
%let BASENAME=UserGroup;	/* Basename of the output file. */
```
When the program runs successfully, four datasets are created and an Excel file is saved.

```
INFO: Retrieved TLA value "XYZ" from environment variable SAS_K8S_NAMESPACE.
INFO: Searching for user and group information. Please wait a moment…
INFO: File "/tmp/UserGroup_20251204_1726.xlsx" has been output.
INFO: The source data for that file is stored in the WORK library.
```

## Output

The file names output by the program are as follows, and include the date and time.
- UserGroup_20250431_1700.xlsx

The Excel file contains the following sheets.

| Sheet | Contents |
| ------ | ------ |
| EnduserList | A list of end users that shows which groups they belong to. |
| UserList | A list of IDs, name, emai, descriptions and state of all users, including the SAS Administrator.<br> The SAS Admin email address has been intentionally set to blank.  |
| GroupList | A list containing the group ID, name and description. |
| MemberList | A list of users or groups included in the group. |
