__declspec(dllimport) void __stdcall ExitProcess(unsigned int);
__declspec(dllimport) void * __stdcall GetStdHandle(unsigned int);
__declspec(dllimport) int __stdcall WriteFile(void *, const void *, unsigned int, unsigned int *, void *);
void mainCRTStartup(void) {
    static const char message[] = "SPICED_RUM_X64_OK\r\n";
    unsigned int written;
    WriteFile(GetStdHandle((unsigned int)-11), message, sizeof(message)-1, &written, 0);
    ExitProcess(0);
}
