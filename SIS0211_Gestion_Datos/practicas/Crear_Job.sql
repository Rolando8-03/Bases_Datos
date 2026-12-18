USE msdb;
GO
DECLARE @job_id uniqueidentifier;
IF EXISTS (SELECT 1 FROM dbo.sysjobs WHERE name=N'JOB_REPORTE_TAMANO_TABLAS_BAT')
    THROW 50001, 'El Job ya existe. Revisarlo antes de recrear.', 1;
EXEC dbo.sp_add_job @job_name=N'JOB_REPORTE_TAMANO_TABLAS_BAT', @enabled=0,
    @description=N'Ejecuta BAT para generar CSV y enviar por Database Mail.', @job_id=@job_id OUTPUT;
EXEC dbo.sp_add_jobstep @job_id=@job_id, @step_name=N'Generar CSV y enviar correo',
    @subsystem=N'CmdExec', @command=N'cmd.exe /d /c "C:\SQLReportes\Ejecutar_Reporte.bat"',
    @on_success_action=1, @on_fail_action=2;
EXEC dbo.sp_add_schedule @schedule_name=N'DIARIO_0600_TAMANO_TABLAS',
    @freq_type=4, @freq_interval=1, @active_start_time=60000;
EXEC dbo.sp_attach_schedule @job_id=@job_id, @schedule_name=N'DIARIO_0600_TAMANO_TABLAS';
EXEC dbo.sp_add_jobserver @job_id=@job_id;
GO
