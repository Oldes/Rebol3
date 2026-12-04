/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2026 Rebol Open Source Contributors
**  REBOL is a trademark of REBOL Technologies
**
**  Licensed under the Apache License, Version 2.0 (the "License");
**  you may not use this file except in compliance with the License.
**  You may obtain a copy of the License at
**
**  http://www.apache.org/licenses/LICENSE-2.0
**
**  Unless required by applicable law or agreed to in writing, software
**  distributed under the License is distributed on an "AS IS" BASIS,
**  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
**  See the License for the specific language governing permissions and
**  limitations under the License.
**
************************************************************************
**
**  Summary: ML-KEM (FIPS 203) - see u-mlkem.c
**  Module:  sys-mlkem.h
**  Notes:   Plain C types only: included also where Rebol headers are not.
**
***********************************************************************/

#ifndef SYS_MLKEM_H
#define SYS_MLKEM_H

#define MLKEM_SHARED_BYTES 32  // shared secret
#define MLKEM_COINS_KEYPAIR 64 // random bytes needed by MLKEM_Keypair
#define MLKEM_COINS_ENCAPS  32 // and by MLKEM_Encaps

typedef struct mlkem_sizes {
	unsigned int public_key;
	unsigned int private_key;
	unsigned int ciphertext;
} MLKEM_SIZES;

int MLKEM_Sizes  (int level, MLKEM_SIZES *s);
int MLKEM_Keypair(int level, unsigned char *pk, unsigned char *sk, const unsigned char *coins);
int MLKEM_Encaps (int level, unsigned char *ct, unsigned char *ss, const unsigned char *pk, const unsigned char *coins);
int MLKEM_Decaps (int level, unsigned char *ss, const unsigned char *ct, const unsigned char *sk);

#endif
