/* This program outputs user and group information into a single Excel file in SAS Viya managed by HMS. */
%let _notes=%sysfunc(GETOPTION(notes));
options nosource nonotes;

%let TLA=%sysget(SAS_K8S_NAMESPACE);
%let TLA=%upcase(%substr(&TLA, 1,3)); /* Three Letter Acronym that identifies the environment of the HMS. */
%let DIR=/tmp;      /* Output directory. */
%let BASENAME=UserGroup;  /* Basename of the output file. */
%put INFO: Retrieved TLA value "&TLA" from environment variable SAS_K8S_NAMESPACE.;

/* Make the output file name. */
%let now=%sysfunc(datetime());
%let dt=%sysfunc(putn(&now,B8601DN8.))_%sysfunc(timepart(&now),B8601TM6.);
%let dt=%substr(&dt,1,13);
%let outfile="&DIR./&BASENAME._&dt..xlsx";

/* Get a list of groups. */
%macro groupList(out=work.groupList, limit=300);
  %local n lib flr;
  %let n=%sysfunc(monotonic());
  %let lib=_LN%sysfunc(putn(&n, z5.));
  %let flr=_FN%sysfunc(putn(&n, z5.));
  filename &flr "/tmp/group.json";

  proc http url="%sysget(SAS_SERVICES_URL)/identities/groups" out=&flr
    query=("limit"="&limit") oauth_bearer=sas_services;
    headers 'Accept'='application/json';
  run;

  %if &SYS_PROCHTTP_STATUS_CODE. eq 200 %then %do;
    libname &lib json fileref=&flr;

    data &out(compress=no);
      length id name $256;
      length providerId $16;
      length description $512;
      length state $16;
      set &lib..items;
      keep id name providerId description state;
      rename id=GroupId name=groupName;
    run;

    libname &lib clear;
  %end;
  %else %do;
    %put status=&SYS_PROCHTTP_STATUS_CODE.;
  %end;
  filename &flr clear;
%mend;

/* Get a list of members included in the group. */
%macro _memberList(id=SASAdministrators, out=work.memberList, limit=300);
  %local n lib flr count;
  %let n=%sysfunc(monotonic());
  %let lib=_LN%sysfunc(putn(&n, z5.));
  %let flr=_FN%sysfunc(putn(&n, z5.));
  %let count=0;
  filename &flr "/tmp/member.json";

  proc http url="%sysget(SAS_SERVICES_URL)/identities/groups/&id/members"
    out=&flr
    query=("softBy"="id:ascending" "limit"="&limit") oauth_bearer=sas_services;
    headers 'Accept'='application/json';
  run;

  %if &SYS_PROCHTTP_STATUS_CODE. eq 200 %then %do;
    libname &lib. json fileref=&flr;

    data _null_;
      set &lib..alldata;
      where p eq 1 and p1 eq 'count' and v eq 1;
      call symputx('count', compress(value), 'L');
    run;

    %if &count > 0 %then %do;

      data &out(compress=no);
        attrib groupId length=$256;
        attrib id length=$256;
        attrib name length=$256;
        attrib providerId length=$16;
        attrib type length=$16;
        set &lib..items;
        groupId="&id";
        keep groupId id name providerId type;
        rename id=userId name=userName;
      run;

    %end;
    %else %do;

      data &out(compress=no);
        length groupId userName userId $256 providerId type $16;
        stop;
      run;

    %end;
    libname &lib clear;
  %end;
  %else %do;
    %put status=&SYS_PROCHTTP_STATUS_CODE.;
  %end;
  filename &flr clear;
%mend;

/* Get a list of members in all groups. */
%macro memberList(out=work.memberListAll);
  %local i imax id;
  %local group member;
  %local notes;
  %let notes=%sysfunc(GETOPTION(notes));
  options nonotes;
  %let group=_groupList;
  %let member=_memberList;
  %groupList(out=&group);

  data _null_;
    attrib name length=$132;
    set &group end=flag;
  
    if flag then do;
      call symputx('imax', compress(put(_N_, best.)));
    end;
    name=compress("var" || put(_N_, best.));
    call symputx(name, trim(groupId));
  run;
  
  %do i=1 %to &imax;
    %let id=&&var&i;
  
    %if &i=1 %then %do;
      %_memberList(id=&id, out=&out);
    %end;
    %else %do;
      %_memberList(id=&id, out=&member);
  
      proc append base=&out data=&member force;
      run;
  
    %end;
  %end;
  
  data &out;
    set &out;
    rename userId=Id userName=Name;
  run;
  
  proc datasets lib=work nolist nowarn;
    delete &group &member;
  quit;
  
  options &notes;
  %put NOTE: memberListAll(out=&out);
  
  %IF %SYSFUNC(EXIST(&out)) %then %do;
    %put NOTE: The data set &out was output.;
  %end;
%mend;

/* Get a list of users. */
%macro userList(tla=, out=work.userList, limit=500);
  %local n lib flr;
  %let n=%sysfunc(monotonic());
  %let lib=_LN%sysfunc(putn(&n, z5.));
  %let flr=_FN%sysfunc(putn(&n, z5.));
  %let tla=%lowcase(&tla);
  filename &flr "/tmp/user.json";

  proc http url="%sysget(SAS_SERVICES_URL)/identities/users" out=&flr
    query=("limit"="&limit") oauth_bearer=sas_services;
    headers 'Accept'='application/json';
  run;

  %if &SYS_PROCHTTP_STATUS_CODE. eq 200 %then %do;
    libname &lib json fileref=&flr;

    data &out(compress=no);
      length id name $256;
      length providerId $16;
      length description $512;
      length state $16;
      length sas enduser 8;
      set &lib..items;
      keep id name description state sas enduser;
      rename id=userId name=userName;

      if not(substr(id, 1, 3)="&tla") then sas=1;
      else sas=0;

      if substr(id, 1, 3) eq "&tla" and (id not in ("&tla.run", "&tla.srv", 
        "&tla.fsadm", "&tla.mmadm", "&tla.demo", "&tla.casadm", "&tla.owner")) then 
        enduser=1;
      else enduser=0;
    run;

    proc sort data=&out;
      by userId;
    run;

    libname &lib clear;
  %end;
  %else %do;
    %put status=&SYS_PROCHTTP_STATUS_CODE.;
  %end;
  filename &flr clear;
%mend;

/* Get a list of end users. */
%macro enduserList(group=work.memberListAll, user=work.userList, 
    out=work.enduserList);
  %local temp1 temp2;

  data;
    stop;
  run;

  %let temp1=&syslast;

  data;
    stop;
  run;

  %let temp2=&syslast;

  proc sql;
    create table &temp1 as
    select * from &group where Id in (select userId from &user where enduser=1) 
      order by Id;
  quit;

  proc transpose data=&temp1 out=&temp2;
    by Id;
    id groupId;
    var groupId;
  run;

  data &out;
    merge &user(in=a keep=UserId UserName rename=(userId=Id userName=Name)) 
      &temp2(in=b);
    by Id;

    if b;
  run;

  proc datasets lib=work nolist nowarn;
    delete %substr(&temp1, 6) %substr(&temp2, 6);
  quit;

%mend;

/* Retrieve the email address from one user ID */
%macro userMail(user=, out=work.mail, debug=0);
  %local n lib flr;
  %let n=%sysfunc(monotonic());
  %let lib=_LN%sysfunc(putn(&n, z5.));
  %let flr=_FN%sysfunc(putn(&n, z5.));
  filename &flr "/tmp/user.json";
  %if &debug=1 %then %do;
    %put DEBUG: userMail(user=&user, out=&out);
  %end;

  proc http url="%sysget(SAS_SERVICES_URL)/identities/users/&user" out=&flr
    oauth_bearer=sas_services;
    headers 'Accept'='application/json'
    'itemType'='application/vnd.sas.identity.user.summary';
  run;

  libname &lib json fileref=&flr;

  data &out(compress=no);
    length userId $256;
    length email $64;

    %if %sysfunc(exist(&lib..emailaddresses)) %then %do;
      set &lib..emailaddresses;
      email=value;
    %end;
    userId="&user";
    keep userId email;
  run;

  libname &lib clear;
  filename &flr clear;
%mend;

/* Create an email list from the user list */
%macro getUserMail(in=work.userlist, out=work.usermail, debug=0);
  %local i count id n notes;
  %let n=%sysfunc(monotonic());
  %let temp=_LT%sysfunc(putn(&n, z5.));
  %let i=0;
  
  %let notes=%sysfunc(getoption(notes));
  options nonotes;

  data _null_;
	/* Keep only the end users */
    set &in(keep=userId) end=flag;
    length name $16;
    name=compress("id" ||put(_N_, best.));
  
    call symputx(name, compress(userId), 'L');
  
    if flag then do;
      call symputx('count', compress(put(_N_, best.)), 'L');
    end;
  run;
  
  data &out(compress=no);
    length userId $256 email $64;
    stop;
  run;
  
  %do i=1 %to &count;
    %let id=&&id&i;
    %userMail(user=&id, out=&temp);
  
    proc append base=&out data=&temp;
    run;  
  %end;
  
  proc datasets lib=work nolist nowarn;
    delete &temp;
  quit;
  
  %if &debug=1 %then
    %put DEBUG: getUserMail(&=in, &=out);

%mend;

/* Add the user's email address to the end-user list */
%macro joinMail(base=, mail=, out=);
  %local temp;

  data;
    stop;
  run;

  %let temp=&syslast;

  proc sql;
    create table &temp as
    select t1.*, t2.email from &base t1, &mail t2
    where t1.id=t2.userId;
  quit;

  data &out(compress=no);
    format id name email;
    set &temp;
  run;
  
  proc datasets lib=work nolist nowarn;
    delete %substr(&temp, 6);
  run;

%mend;

/* Write the list of members and groups to an Excel file. */
%macro outputExcel(enduser=, user=, group=, member=, file="/tmp/foo.xlsx");
  ods excel file=&file;
  ods excel options(sheet_name="EnduserList");

  proc print data=&enduser;
  run;

  ods excel options(sheet_name="UserList");

  proc print data=&user;
  run;

  ods excel options(sheet_name="GroupList");

  data &group;
    format groupId groupName providerId description state;
    length description $128;
    set &group(rename=(description=var1));
    description=var1;
    drop var1;
  run;

  proc print data=&group;
  run;

  ods excel options(sheet_name="MemberList");

  proc print data=&member;
  run;
  %if &syserr=0 %then %do;
	%put INFO: File &file has been output.;
	%put INFO: The source data for that file is stored in the WORK library.;
	%put ;
  %end;
  %else %do;
	%put INFO: Failed to create an Excel file(&=syserr).;
	%put ;
  %end;

  ods excel close;

%mend;

%put INFO: Searching for user and group information. Please wait a moment…;

%groupList(out=work.groupList);
%memberList(out=work.memberList);
%userList(tla=&TLA, out=work.userList);

%getUserMail(in=work.userList, out=work.userMail);
data work.userList;
  format userId userName email;
  merge work.userList work.userMail(keep=email);
  /* Only end users leave their email addresses */
  if sas eq 1 then email="";
run;

%enduserList(group=work.memberList, user=work.userList, out=work.enduserList);
%joinMail(base=work.enduserList, mail=work.userMail, out=work.enduserList);
%outputExcel(enduser=work.enduserList, group=work.groupList, user=work.userList, member=work.memberList, file=&outfile);

proc datasets lib=work nolist nowarn;
  delete userMail;
quit;

options source &_notes;
