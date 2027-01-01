/* sp-drvstorm: a few threads install, start, use, stop and remove small kernel drivers at the same time, the way
 * an anti-cheat does with its own (sp-storm.h). The driver is this file too: it answers requests, keeps some of
 * them waiting (they get answered, cancelled, or the program that sent them quits), and uses system threads,
 * work items, timers and the notifications about processes, threads, DLLs and handles.
 *
 * sp-drvstorm [seconds [threads [seed [op,op,...]]]]: needs sp-drvstorm.sys next to it. The services are called
 * sp-drv-*. Exit code 0 = fine, 1 = hung, 2 = no such action, 3 = wrong results (listed), 4 = the driver does not
 * start, anything else = crashed.
 * Build (the driver is always 64-bit; i686 for the 32-bit program; <ddk> is the ddk folder of the mingw headers):
 *   x86_64-w64-mingw32-gcc -O2 -Wall -DSP_SYS -I<ddk> -nostdlib -Wl,--dynamicbase -Wl,--subsystem,native \
 *     -Wl,-e,DriverEntry -o sp-drvstorm.sys sp-drvstorm.c -lntoskrnl
 *   x86_64-w64-mingw32-gcc -O2 -Wall -static -o sp-drvstorm.exe sp-drvstorm.c -ladvapi32
 */
#define _WIN32_WINNT 0x0A00

#define CODE( n ) CTL_CODE( FILE_DEVICE_UNKNOWN, 0x800 + (n), METHOD_BUFFERED, FILE_ANY_ACCESS )
#define IOCTL_ECHO    CODE( 0 )   /* gives every byte back ^ 0x5a */
#define IOCTL_WAIT    CODE( 1 )   /* waits until IOCTL_KICK, a cancel, or the driver stops */
#define IOCTL_KICK    CODE( 2 )   /* answers everything that waits; returns how many */
#define IOCTL_THREADS CODE( 3 )   /* n system threads count together; returns the sum */
#define IOCTL_WORK    CODE( 4 )   /* n work items; returns how many ran */
#define IOCTL_TIMER   CODE( 5 )   /* a timer that is set again and again while it fires; returns how often it was set */
#define IOCTL_NOTIFY  CODE( 6 )   /* 1 = ask for all notifications, 0 = no more */
#define IOCTL_SEEN    CODE( 7 )   /* returns struct seen */
#define IOCTL_PROCESS CODE( 8 )   /* looks up a process id; returns the id that the object has */
#define IOCTL_HANDLES CODE( 9 )   /* no more notifications about handles, the others stay */

struct seen { unsigned int processes, threads, images, handles; };

#ifdef SP_SYS

#include <ntifs.h>

/* the headers want these two linked the way only Microsoft's linker does it, so go through the import table */
extern POBJECT_TYPE *__imp_PsProcessType, *__imp_PsThreadType;

#define TAG 0x7053   /* Sp */

struct work { PIO_WORKITEM item; LONG *ran, left; KEVENT *done; };

static LIST_ENTRY waiting;
static KSPIN_LOCK waiting_lock;
static UNICODE_STRING link_name;
static WCHAR link_buffer[80], device_buffer[80];
static BOOLEAN notify_on;
static FAST_MUTEX notify_mutex;
static void *ob_handle;
static struct seen seen;

static NTSTATUS complete( IRP *irp, NTSTATUS status, ULONG_PTR size )
{
    irp->IoStatus.Status = status;
    irp->IoStatus.Information = size;
    IoCompleteRequest( irp, IO_NO_INCREMENT );
    return status;
}

static void NTAPI cancel_wait( DEVICE_OBJECT *device, IRP *irp )
{
    KIRQL irql;

    IoReleaseCancelSpinLock( irp->CancelIrql );
    KeAcquireSpinLock( &waiting_lock, &irql );
    RemoveEntryList( &irp->Tail.Overlay.ListEntry );
    KeReleaseSpinLock( &waiting_lock, irql );
    complete( irp, STATUS_CANCELLED, 0 );
}

static NTSTATUS wait_irp( IRP *irp )
{
    KIRQL irql;

    KeAcquireSpinLock( &waiting_lock, &irql );
    IoMarkIrpPending( irp );
    InsertTailList( &waiting, &irp->Tail.Overlay.ListEntry );
    IoSetCancelRoutine( irp, cancel_wait );
    if (irp->Cancel && IoSetCancelRoutine( irp, NULL ))
    {
        RemoveEntryList( &irp->Tail.Overlay.ListEntry );
        KeReleaseSpinLock( &waiting_lock, irql );
        complete( irp, STATUS_CANCELLED, 0 );
        return STATUS_PENDING;
    }
    KeReleaseSpinLock( &waiting_lock, irql );
    return STATUS_PENDING;
}

/* answer what waits, or only what this open file sent */
static ULONG kick( FILE_OBJECT *file )
{
    LIST_ENTRY *entry, *next, ready;
    ULONG count = 0;
    KIRQL irql;

    InitializeListHead( &ready );
    KeAcquireSpinLock( &waiting_lock, &irql );
    for (entry = waiting.Flink; entry != &waiting; entry = next)
    {
        IRP *irp = CONTAINING_RECORD( entry, IRP, Tail.Overlay.ListEntry );

        next = entry->Flink;
        if (file && IoGetCurrentIrpStackLocation( irp )->FileObject != file) continue;
        if (!IoSetCancelRoutine( irp, NULL )) continue;   /* cancel_wait has it */
        RemoveEntryList( entry );
        InsertTailList( &ready, entry );
    }
    KeReleaseSpinLock( &waiting_lock, irql );
    while (!IsListEmpty( &ready ))
    {
        IRP *irp = CONTAINING_RECORD( RemoveHeadList( &ready ), IRP, Tail.Overlay.ListEntry );

        *(ULONG *)irp->AssociatedIrp.SystemBuffer = 0x600d;
        complete( irp, STATUS_SUCCESS, sizeof(ULONG) );
        count++;
    }
    return count;
}

static void NTAPI count_thread( void *arg )
{
    LONG *sum = arg;
    LARGE_INTEGER time;

    for (int i = 0; i < 100; i++) InterlockedIncrement( sum );
    time.QuadPart = -1000;
    KeDelayExecutionThread( KernelMode, FALSE, &time );
    for (int i = 0; i < 100; i++) InterlockedIncrement( sum );
    PsTerminateSystemThread( STATUS_SUCCESS );
}

static ULONG threads( ULONG count )
{
    void *objects[8];
    LONG sum = 0;

    if (count > ARRAYSIZE(objects)) count = ARRAYSIZE(objects);
    for (ULONG i = 0; i < count; i++)
    {
        HANDLE handle;

        objects[i] = NULL;
        if (PsCreateSystemThread( &handle, THREAD_ALL_ACCESS, NULL, NULL, NULL, count_thread, &sum )) continue;
        ObReferenceObjectByHandle( handle, SYNCHRONIZE, *__imp_PsThreadType, KernelMode, &objects[i], NULL );
        ZwClose( handle );
    }
    for (ULONG i = 0; i < count; i++)
    {
        if (!objects[i]) continue;
        KeWaitForSingleObject( objects[i], Executive, KernelMode, FALSE, NULL );
        ObDereferenceObject( objects[i] );
    }
    return sum;
}

static void NTAPI run_work( DEVICE_OBJECT *device, void *arg )
{
    struct work *work = arg;

    InterlockedIncrement( work->ran );
    if (!InterlockedDecrement( &work->left )) KeSetEvent( work->done, IO_NO_INCREMENT, FALSE );
}

static ULONG work_items( DEVICE_OBJECT *device, ULONG count )
{
    LONG ran = 0;

    for (ULONG i = 0; i < count; i++)
    {
        struct work work = { IoAllocateWorkItem( device ), &ran, 1 };
        KEVENT done;

        KeInitializeEvent( &done, NotificationEvent, FALSE );
        work.done = &done;
        if (!work.item) break;
        IoQueueWorkItem( work.item, run_work, DelayedWorkQueue, &work );
        KeWaitForSingleObject( &done, Executive, KernelMode, FALSE, NULL );
        IoFreeWorkItem( work.item );
    }
    return ran;
}

static void NTAPI timer_dpc( KDPC *dpc, void *context, void *arg1, void *arg2 )
{
    InterlockedIncrement( context );
}

static ULONG set_timer( ULONG count )
{
    LARGE_INTEGER due;
    KTIMER *timer = ExAllocatePoolWithTag( NonPagedPool, sizeof(*timer) + sizeof(KDPC) + sizeof(LONG), TAG );
    KDPC *dpc = (KDPC *)(timer + 1);
    LONG *fired = (LONG *)(dpc + 1);
    ULONG i;

    if (!timer) return 0;
    *fired = 0;
    KeInitializeTimer( timer );
    KeInitializeDpc( dpc, timer_dpc, fired );
    due.QuadPart = -10000;
    for (i = 0; i < count; i++)
    {
        KeSetTimerEx( timer, due, 1, dpc );    /* fires every millisecond until it is set again */
        if (i % 4 == 3) KeWaitForSingleObject( timer, Executive, KernelMode, FALSE, NULL );
    }
    KeCancelTimer( timer );
    KeFlushQueuedDpcs();
    ExFreePoolWithTag( timer, TAG );
    return i;
}

static void NTAPI process_event( HANDLE parent, HANDLE id, BOOLEAN create ) { InterlockedIncrement( (LONG *)&seen.processes ); }
static void NTAPI thread_event( HANDLE process, HANDLE id, BOOLEAN create ) { InterlockedIncrement( (LONG *)&seen.threads ); }
static void NTAPI image_event( UNICODE_STRING *name, HANDLE process, IMAGE_INFO *info )
{
    ULONG sum = 0;

    if (name) for (ULONG i = 0; i < name->Length / sizeof(WCHAR); i++) sum += name->Buffer[i];
    InterlockedAdd( (LONG *)&seen.images, sum ? 1 : 0 );
}
static OB_PREOP_CALLBACK_STATUS NTAPI handle_event( void *context, OB_PRE_OPERATION_INFORMATION *info )
{
    InterlockedIncrement( (LONG *)&seen.handles );
    return OB_PREOP_SUCCESS;
}

static NTSTATUS notify( BOOLEAN on )
{
    NTSTATUS status = STATUS_SUCCESS;

    ExAcquireFastMutex( &notify_mutex );
    if (on && !notify_on)
    {
        OB_OPERATION_REGISTRATION ops[2] =
        {
            { __imp_PsProcessType, OB_OPERATION_HANDLE_CREATE | OB_OPERATION_HANDLE_DUPLICATE, handle_event },
            { __imp_PsThreadType, OB_OPERATION_HANDLE_CREATE | OB_OPERATION_HANDLE_DUPLICATE, handle_event },
        };
        OB_CALLBACK_REGISTRATION reg = { OB_FLT_REGISTRATION_VERSION, 2, {0}, NULL, ops };

        RtlInitUnicodeString( &reg.Altitude, L"321000" );
        /* each kind has a limit that all drivers share, so any of them may say no */
        if (!(status = PsSetCreateProcessNotifyRoutine( process_event, FALSE )))
        {
            if (!(status = PsSetCreateThreadNotifyRoutine( thread_event )))
            {
                if (!(status = PsSetLoadImageNotifyRoutine( image_event )))
                {
                    if (!(status = ObRegisterCallbacks( &reg, &ob_handle ))) notify_on = TRUE;
                    else PsRemoveLoadImageNotifyRoutine( image_event );
                }
                if (status) PsRemoveCreateThreadNotifyRoutine( thread_event );
            }
            if (status) PsSetCreateProcessNotifyRoutine( process_event, TRUE );
        }
    }
    else if (!on && notify_on)
    {
        if (ob_handle) ObUnRegisterCallbacks( ob_handle );
        ob_handle = NULL;
        PsRemoveLoadImageNotifyRoutine( image_event );
        PsRemoveCreateThreadNotifyRoutine( thread_event );
        PsSetCreateProcessNotifyRoutine( process_event, TRUE );
        notify_on = FALSE;
    }
    ExReleaseFastMutex( &notify_mutex );
    return status;
}

static void no_handles( void )
{
    ExAcquireFastMutex( &notify_mutex );
    if (notify_on && ob_handle) ObUnRegisterCallbacks( ob_handle );
    ob_handle = NULL;
    ExReleaseFastMutex( &notify_mutex );
}

static NTSTATUS NTAPI control( DEVICE_OBJECT *device, IRP *irp )
{
    IO_STACK_LOCATION *stack = IoGetCurrentIrpStackLocation( irp );
    ULONG in = stack->Parameters.DeviceIoControl.InputBufferLength, out = stack->Parameters.DeviceIoControl.OutputBufferLength;
    ULONG *value = irp->AssociatedIrp.SystemBuffer;

    if (stack->Parameters.DeviceIoControl.IoControlCode == IOCTL_ECHO)
    {
        for (ULONG i = 0; i < in; i++) ((UCHAR *)value)[i] ^= 0x5a;
        return complete( irp, STATUS_SUCCESS, min( in, out ) );
    }
    if (in < sizeof(*value) || out < sizeof(struct seen)) return complete( irp, STATUS_BUFFER_TOO_SMALL, 0 );
    switch (stack->Parameters.DeviceIoControl.IoControlCode)
    {
    case IOCTL_WAIT: return wait_irp( irp );
    case IOCTL_KICK: *value = kick( NULL ); break;
    case IOCTL_THREADS: *value = threads( *value ); break;
    case IOCTL_WORK: *value = work_items( device, *value ); break;
    case IOCTL_TIMER: *value = set_timer( *value ); break;
    case IOCTL_NOTIFY: return complete( irp, notify( !!*value ), 0 );
    case IOCTL_HANDLES: no_handles(); break;
    case IOCTL_SEEN: *(struct seen *)value = seen; return complete( irp, STATUS_SUCCESS, sizeof(seen) );
    case IOCTL_PROCESS:
    {
        PEPROCESS process;
        NTSTATUS status = PsLookupProcessByProcessId( ULongToHandle( *value ), &process );

        if (status) return complete( irp, status, 0 );
        *value = HandleToULong( PsGetProcessId( process ));
        ObDereferenceObject( process );
        break;
    }
    default: return complete( irp, STATUS_INVALID_DEVICE_REQUEST, 0 );
    }
    return complete( irp, STATUS_SUCCESS, sizeof(*value) );
}

static NTSTATUS NTAPI create( DEVICE_OBJECT *device, IRP *irp ) { return complete( irp, STATUS_SUCCESS, 0 ); }

static NTSTATUS NTAPI cleanup( DEVICE_OBJECT *device, IRP *irp )
{
    kick( IoGetCurrentIrpStackLocation( irp )->FileObject );
    return complete( irp, STATUS_SUCCESS, 0 );
}

static void NTAPI unload( DRIVER_OBJECT *driver )
{
    notify( FALSE );
    IoDeleteSymbolicLink( &link_name );
    kick( NULL );
    IoDeleteDevice( driver->DeviceObject );
}

NTSTATUS NTAPI DriverEntry( DRIVER_OBJECT *driver, UNICODE_STRING *path )
{
    static const WCHAR device_prefix[] = L"\\Device\\", link_prefix[] = L"\\DosDevices\\";
    static ULONG starts;
    ULONG start = path->Length / sizeof(WCHAR), len;
    UNICODE_STRING device_name;
    DEVICE_OBJECT *device;
    NTSTATUS status;

    InitializeListHead( &waiting );
    KeInitializeSpinLock( &waiting_lock );
    ExInitializeFastMutex( &notify_mutex );
    while (start && path->Buffer[start - 1] != '\\') start--;
    len = min( path->Length / sizeof(WCHAR) - start, 60 );
    /* one that doesn't want to start; the next try gets a fresh copy of the driver */
    if (len > 5 && path->Buffer[start + len - 1] == 'l' && !starts++) return STATUS_UNSUCCESSFUL;
    for (ULONG i = 0; i < ARRAYSIZE(device_prefix) - 1; i++) device_buffer[i] = device_prefix[i];
    for (ULONG i = 0; i < ARRAYSIZE(link_prefix) - 1; i++) link_buffer[i] = link_prefix[i];
    for (ULONG i = 0; i < len; i++)
        device_buffer[ARRAYSIZE(device_prefix) - 1 + i] = link_buffer[ARRAYSIZE(link_prefix) - 1 + i] = path->Buffer[start + i];
    RtlInitUnicodeString( &device_name, device_buffer );
    RtlInitUnicodeString( &link_name, link_buffer );

    if ((status = IoCreateDevice( driver, 0, &device_name, FILE_DEVICE_UNKNOWN, 0, FALSE, &device ))) return status;
    if ((status = IoCreateSymbolicLink( &link_name, &device_name )))
    {
        IoDeleteDevice( device );
        return status;
    }
    driver->MajorFunction[IRP_MJ_CREATE] = driver->MajorFunction[IRP_MJ_CLOSE] = create;
    driver->MajorFunction[IRP_MJ_CLEANUP] = cleanup;
    driver->MajorFunction[IRP_MJ_DEVICE_CONTROL] = control;
    driver->DriverUnload = unload;
    device->Flags &= ~DO_DEVICE_INITIALIZING;
    return STATUS_SUCCESS;
}

#else  /* the program */

#include <windows.h>
#include <winioctl.h>
#include <tlhelp32.h>
#include "sp-storm.h"

static char sys_path[MAX_PATH];
static SC_HANDLE manager;
static char main_name[64], shared_names[2][64];

static HANDLE open_device( const char *name, DWORD flags )
{
    char path[100];

    sprintf( path, "\\\\.\\%s", name );
    return CreateFileA( path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, flags, NULL );
}

/* one request with a number that gives a number back */
static BOOL ask( HANDLE device, DWORD code, unsigned int in, unsigned int *ret )
{
    unsigned int buffer[4] = { in };
    DWORD size = 0;
    BOOL ok = DeviceIoControl( device, code, buffer, sizeof(buffer), buffer, sizeof(buffer), &size, NULL );

    if (ret) *ret = buffer[0];
    return ok;
}

static void use_device( HANDLE device )
{
    unsigned char in[3000], out[3000];
    unsigned int value, count;
    DWORD size, got = 0;

    switch (rnd( 5 ))
    {
    case 0:
        CHECK( ask( device, IOCTL_THREADS, count = 1 + rnd( 4 ), &value ) && value == count * 200, value, count );
        break;
    case 1:
        CHECK( ask( device, IOCTL_WORK, count = 1 + rnd( 5 ), &value ) && value == count, value, count );
        break;
    case 2:
        CHECK( ask( device, IOCTL_PROCESS, GetCurrentProcessId(), &value ) && value == GetCurrentProcessId(), value, 0 );
        break;
    default:
        size = 1 + rnd( sizeof(in) );
        for (DWORD i = 0; i < size; i++) in[i] = rnd( 256 );
        CHECK( DeviceIoControl( device, IOCTL_ECHO, in, size, out, size, &got, NULL ) && got == size, got, size );
        for (DWORD i = 0; i < got; i++) if (out[i] != (in[i] ^ 0x5a)) { CHECK( !"echo", i, out[i] ); break; }
    }
}

/* a DLL that this program doesn't use, so that the driver hears of it */
static void load_dll( void )
{
    static const WCHAR *const names[] = { L"cabinet.dll", L"msimg32.dll", L"avifil32.dll", L"wsock32.dll", L"lz32.dll" };
    HMODULE module = LoadLibraryW( names[rnd( ARRAYSIZE(names) )] );

    CHECK( module, 0, 0 );
    FreeLibrary( module );
}

static struct seen get_seen( HANDLE device )
{
    unsigned int buffer[4] = {0};
    struct seen seen = {0};
    DWORD size;

    CHECK( DeviceIoControl( device, IOCTL_SEEN, buffer, 16, &seen, sizeof(seen), &size, NULL ), 0, 0 );
    return seen;
}

static BOOL wait_state( SC_HANDLE service, DWORD state, DWORD *last )
{
    SERVICE_STATUS_PROCESS status;
    DWORD size, start = GetTickCount();

    do
    {
        if (!QueryServiceStatusEx( service, SC_STATUS_PROCESS_INFO, (BYTE *)&status, sizeof(status), &size )) return FALSE;
        if ((*last = status.dwCurrentState) == state) return TRUE;
        Sleep( 5 );
    } while (GetTickCount() - start < 15000);
    return FALSE;
}

/* install a driver under a name of its own, start it, use it, stop it, remove it */
static void op_driver( void )
{
    static LONG number;
    char name[64], path[MAX_PATH];
    SERVICE_STATUS status;
    SC_HANDLE service;
    HANDLE device;
    DWORD last = 0;

    sprintf( name, "sp-drv-%lu-%ld", GetCurrentProcessId(), InterlockedIncrement( &number ));
    sprintf( path, "%s\\%s.sys", self->dir, name );
    CHECK( CopyFileA( sys_path, path, FALSE ), 0, 0 );
    service = CreateServiceA( manager, name, name, SERVICE_ALL_ACCESS, SERVICE_KERNEL_DRIVER, SERVICE_DEMAND_START,
                              SERVICE_ERROR_NORMAL, path, NULL, NULL, NULL, NULL, NULL );
    CHECK( service, 0, 0 );
    if (!service) { DeleteFileA( path ); return; }
    CHECK( StartServiceA( service, 0, NULL ), 0, 0 );
    CHECK( wait_state( service, SERVICE_RUNNING, &last ), last, 0 );
    device = open_device( name, 0 );
    CHECK( device != INVALID_HANDLE_VALUE, 0, 0 );
    if (device != INVALID_HANDLE_VALUE)
    {
        BOOL told = !rnd( 3 ) && ask( device, IOCTL_NOTIFY, 1, NULL );   /* may say no when too many drivers ask */

        for (int i = 1 + rnd( 6 ); i; i--) use_device( device );
        if (told && rnd( 2 ))
        {
            struct seen before;
            int i;

            CHECK( ask( device, IOCTL_HANDLES, 0, NULL ), 0, 0 );
            before = get_seen( device );
            for (i = 0; i < 100 && get_seen( device ).images == before.images; i++)
            {
                load_dll();
                Sleep( 10 );
            }
            CHECK( i < 100, before.images, 0 );
        }
        if (told && rnd( 2 )) CHECK( ask( device, IOCTL_NOTIFY, 0, NULL ), 0, 0 );   /* else the driver does it when it stops */
        CloseHandle( device );
    }
    CHECK( ControlService( service, SERVICE_CONTROL_STOP, &status ), 0, 0 );
    CHECK( wait_state( service, SERVICE_STOPPED, &last ), last, 0 );
    CHECK( (device = open_device( name, 0 )) == INVALID_HANDLE_VALUE && GetLastError() == ERROR_FILE_NOT_FOUND, GetLastError(), 0 );
    if (device != INVALID_HANDLE_VALUE) CloseHandle( device );
    CHECK( DeleteService( service ), 0, 0 );
    CloseServiceHandle( service );
    CHECK( DeleteFileA( path ), 0, 0 );
}

/* several threads start and stop the same driver, some of them while others still use it */
static void op_shared( void )
{
    const char *name = shared_names[rnd( 2 )];
    SC_HANDLE service = OpenServiceA( manager, name, SERVICE_ALL_ACCESS );
    SERVICE_STATUS status;
    unsigned char in[100] = { 1, 2, 3 };
    HANDLE device;
    DWORD got;

    CHECK( service, 0, 0 );
    if (!service) return;
    if (!StartServiceA( service, 0, NULL ))
        CHECK( GetLastError() == ERROR_SERVICE_ALREADY_RUNNING || GetLastError() == ERROR_ALREADY_EXISTS ||
               GetLastError() == ERROR_SERVICE_CANNOT_ACCEPT_CTRL, 0, 0 );
    if ((device = open_device( name, 0 )) != INVALID_HANDLE_VALUE)
    {
        /* it may go away any time, but an answer has to be right */
        for (int i = rnd( 10 ); i; i--)
            if (DeviceIoControl( device, IOCTL_ECHO, in, sizeof(in), in, sizeof(in), &got, NULL ))
            {
                CHECK( got == sizeof(in) && in[0] == (1 ^ 0x5a) && in[99] == 0x5a, in[0], got );
                for (int j = 0; j < sizeof(in); j++) in[j] ^= 0x5a;
            }
        CloseHandle( device );
    }
    if (rnd( 2 ) && !ControlService( service, SERVICE_CONTROL_STOP, &status ))
        CHECK( GetLastError() == ERROR_SERVICE_NOT_ACTIVE || GetLastError() == ERROR_SERVICE_CANNOT_ACCEPT_CTRL ||
               GetLastError() == ERROR_INVALID_SERVICE_CONTROL || GetLastError() == ERROR_FILE_NOT_FOUND, 0, 0 );
    CloseServiceHandle( service );
}

static void op_use( void )
{
    HANDLE device = open_device( main_name, 0 );

    CHECK( device != INVALID_HANDLE_VALUE, 0, 0 );
    if (device == INVALID_HANDLE_VALUE) return;
    for (int i = 1 + rnd( 10 ); i; i--) use_device( device );
    CHECK( CloseHandle( device ), 0, 0 );
}

/* kernel timers that are set again while they fire */
static void op_timer( void )
{
    HANDLE device = open_device( main_name, 0 );
    unsigned int value, count = 1 + rnd( 20 );

    CHECK( device != INVALID_HANDLE_VALUE, 0, 0 );
    if (device == INVALID_HANDLE_VALUE) return;
    CHECK( ask( device, IOCTL_TIMER, count, &value ) && value == count, value, count );
    CloseHandle( device );
}

/* requests that wait: answered, or cancelled one by one or all. Wine never tells a driver that the last handle was
 * closed while requests wait (IRP_MJ_CLEANUP), so that isn't tried here. */
static void op_wait( void )
{
    HANDLE device = open_device( main_name, FILE_FLAG_OVERLAPPED );
    unsigned int buffers[8][4], count = 1 + rnd( 8 ), how = rnd( 3 ), value;
    OVERLAPPED ov[8] = {{0}};
    DWORD size;

    CHECK( device != INVALID_HANDLE_VALUE, 0, 0 );
    if (device == INVALID_HANDLE_VALUE) return;
    for (unsigned int i = 0; i < count; i++)
    {
        ov[i].hEvent = CreateEventW( NULL, TRUE, FALSE, NULL );
        CHECK( !DeviceIoControl( device, IOCTL_WAIT, buffers[i], 16, buffers[i], 16, NULL, &ov[i] ) && GetLastError() == ERROR_IO_PENDING, i, 0 );
    }
    if (rnd( 2 )) Sleep( rnd( 3 ));
    switch (how)
    {
    case 0:
    {
        HANDLE other = open_device( main_name, 0 );

        CHECK( ask( other, IOCTL_KICK, 0, &value ), 0, 0 );
        CloseHandle( other );
        CancelIo( device );    /* the kick may have come too early for the last ones */
        break;
    }
    case 1: CancelIoEx( device, NULL ); break;
    case 2: for (unsigned int i = 0; i < count; i++) CancelIoEx( device, &ov[i] ); break;
    }
    for (unsigned int i = 0; i < count; i++)
    {
        CHECK( !WaitForSingleObject( ov[i].hEvent, 10000 ), i, how );
        /* other threads kick too */
        if (GetOverlappedResult( device, &ov[i], &size, FALSE )) CHECK( size == 4 && buffers[i][0] == 0x600d, size, buffers[i][0] );
        else CHECK( GetLastError() == ERROR_OPERATION_ABORTED, i, how );
        CloseHandle( ov[i].hEvent );
    }
    CloseHandle( device );
}

/* this program again, with requests that still wait when it ends */
static int child( const char *name )
{
    static unsigned int buffers[4][4];
    static OVERLAPPED ov[4];
    HANDLE device = open_device( name, FILE_FLAG_OVERLAPPED );

    if (device == INVALID_HANDLE_VALUE) return 5;
    for (int i = 0; i < 4; i++)
        if (DeviceIoControl( device, IOCTL_WAIT, buffers[i], 16, buffers[i], 16, NULL, &ov[i] ) || GetLastError() != ERROR_IO_PENDING) return 6;
    if (GetTickCount() & 16) TerminateProcess( GetCurrentProcess(), 7 );
    return 7;
}

static void op_quit( void )
{
    char exe[MAX_PATH], cmd[MAX_PATH + 100];
    STARTUPINFOA startup = { sizeof(startup) };
    PROCESS_INFORMATION info;
    DWORD code = 0;

    GetModuleFileNameA( NULL, exe, sizeof(exe) );
    sprintf( cmd, "\"%s\" child %s", exe, main_name );
    CHECK( CreateProcessA( NULL, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &info ), 0, 0 );
    CHECK( !WaitForSingleObject( info.hProcess, 25000 ), 0, 0 );
    GetExitCodeProcess( info.hProcess, &code );
    CHECK( code == 7, code, 0 );
    CloseHandle( info.hThread );
    CloseHandle( info.hProcess );
}

/* what the driver is told about: handles that this program opens */
static void op_events( void )
{
    HANDLE device = open_device( main_name, 0 ), process, thread;
    struct seen before, after;

    CHECK( device != INVALID_HANDLE_VALUE, 0, 0 );
    if (device == INVALID_HANDLE_VALUE) return;
    before = get_seen( device );
    load_dll();
    for (int i = 0; i < 20; i++)
    {
        process = OpenProcess( PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, FALSE, GetCurrentProcessId() );
        CHECK( process, 0, 0 );
        CloseHandle( process );
        thread = OpenThread( THREAD_QUERY_INFORMATION, FALSE, GetCurrentThreadId() );
        CHECK( thread, 0, 0 );
        CloseHandle( thread );
    }
    for (int i = 0; i < 200; i++)
    {
        after = get_seen( device );
        if (after.handles - before.handles >= 20) break;
        Sleep( 20 );
    }
    CHECK( after.handles - before.handles >= 20, before.handles, after.handles );
    CloseHandle( device );
}

/* a driver that doesn't want to start */
static void op_fail( void )
{
    static LONG number;
    char name[64], path[MAX_PATH];
    SC_HANDLE service;

    sprintf( name, "sp-drv-%lu-%ld-fail", GetCurrentProcessId(), InterlockedIncrement( &number ));
    sprintf( path, "%s\\%s.sys", self->dir, name );
    CHECK( CopyFileA( sys_path, path, FALSE ), 0, 0 );
    service = CreateServiceA( manager, name, name, SERVICE_ALL_ACCESS, SERVICE_KERNEL_DRIVER, SERVICE_DEMAND_START,
                              SERVICE_ERROR_NORMAL, path, NULL, NULL, NULL, NULL, NULL );
    CHECK( service, 0, 0 );
    if (service)
    {
        for (int i = 1 + rnd( 3 ); i; i--) CHECK( !StartServiceA( service, 0, NULL ), i, 0 );
        CHECK( DeleteService( service ), 0, 0 );
        CloseServiceHandle( service );
    }
    DeleteFileA( path );   /* Wine keeps such a driver in memory, so the file stays in use */
}

/* the list of services while they come and go */
static void op_list( void )
{
    DWORD needed = 0, count = 0, resume = 0, size = 65536;
    ENUM_SERVICE_STATUSA *list = malloc( size );
    BOOL found = FALSE;

    CHECK( EnumServicesStatusA( manager, SERVICE_DRIVER, SERVICE_STATE_ALL, list, size, &needed, &count, &resume ), needed, count );
    for (DWORD i = 0; i < count; i++) if (!strcmp( list[i].lpServiceName, main_name )) found = TRUE;
    CHECK( found, count, 0 );
    free( list );
}

static const struct storm_op ops[] =
{
    { "driver", op_driver }, { "shared", op_shared }, { "use", op_use }, { "timer", op_timer }, { "wait", op_wait }, { "quit", op_quit },
    { "events", op_events }, { "fail", op_fail }, { "list", op_list },
};

static SC_HANDLE install( const char *name )
{
    char path[MAX_PATH + 80];
    SC_HANDLE service;

    GetTempPathA( MAX_PATH, path );
    sprintf( path + strlen( path ), "%s.sys", name );
    if (!CopyFileA( sys_path, path, FALSE )) return NULL;
    service = CreateServiceA( manager, name, name, SERVICE_ALL_ACCESS, SERVICE_KERNEL_DRIVER, SERVICE_DEMAND_START,
                              SERVICE_ERROR_NORMAL, path, NULL, NULL, NULL, NULL, NULL );
    return service;
}

int main( int argc, char **argv )
{
    SC_HANDLE service;
    HANDLE device;

    if (argc > 2 && !strcmp( argv[1], "child" )) return child( argv[2] );
    GetModuleFileNameA( NULL, sys_path, sizeof(sys_path) );
    strcpy( strrchr( sys_path, '\\' ) + 1, "sp-drvstorm.sys" );
    manager = OpenSCManagerA( NULL, NULL, SC_MANAGER_ALL_ACCESS );
    sprintf( main_name, "sp-drv-%lu-t%lu", GetCurrentProcessId(), GetTickCount() );  /* the service stays, and a process id comes back */
    sprintf( shared_names[0], "%s-a", main_name );
    sprintf( shared_names[1], "%s-b", main_name );
    if (!manager || !(service = install( main_name )) || !StartServiceA( service, 0, NULL ) ||
        (device = open_device( main_name, 0 )) == INVALID_HANDLE_VALUE || !ask( device, IOCTL_NOTIFY, 1, NULL ) ||
        !install( shared_names[0] ) || !install( shared_names[1] ))
    {
        printf( "the driver does not start, error %lu\n", GetLastError() );
        return 4;
    }
    storm( argc, argv, ops, ARRAYSIZE(ops) );
}
#endif
