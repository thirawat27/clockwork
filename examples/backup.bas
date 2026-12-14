' A backup every night at 01:00: copies a file to a folder with the date in
' its name, and keeps a log. Change the names below, and leave it running.
'   qb run examples/backup.bas
'$IMPORT:'clockwork'
$CONSOLE:ONLY
CONST source = "shop.db", folder = "backups"

Job "backup", "daily 01:00"
PRINT "The first backup is at "; NextRun("backup"); ". Ctrl+C to stop."
DO WHILE ClockWait
    IF Due("backup") THEN
        IF NOT _DIREXISTS(folder) THEN MKDIR folder
        target$ = folder + "/" + LEFT$(ClockText(ClockNow), 10) + "-" + source
        IF _FILEEXISTS(source) THEN
            OPEN source FOR BINARY AS #1: bytes$ = SPACE$(LOF(1)): GET #1, , bytes$: CLOSE #1
            OPEN target$ FOR BINARY AS #1: PUT #1, , bytes$: CLOSE #1
            Note "copied " + source + " to " + target$
        ELSE
            Note "there is no " + source
        END IF
        Note "the next backup is at " + NextRun("backup")
    END IF
LOOP
SYSTEM

SUB Note (text AS STRING)
    PRINT ClockText(ClockNow); "  "; text
    OPEN "backup.log" FOR APPEND AS #2: PRINT #2, ClockText(ClockNow); "  "; text: CLOSE #2
END SUB
