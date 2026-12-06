#ifndef MWRBridge_Bridging_Header_h
#define MWRBridge_Bridging_Header_h

#include <stdint.h>

void mwr_free_string(char *ptr);
char *mwr_test_connection(const char *ip, const char *pairing_path);
char *mwr_list_apps(const char *ip, const char *pairing_path);
char *mwr_afc_list(const char *ip, const char *pairing_path, const char *bundle_id, const char *remote_dir);
char *mwr_afc_inject(const char *ip, const char *pairing_path, const char *bundle_id, const char *local_file, const char *remote_path);
char *mwr_afc_restore(const char *ip, const char *pairing_path, const char *bundle_id, const char *remote_path);

#endif