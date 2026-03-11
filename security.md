## Security Analysis
Here, I will be taliking about the security practices that I used in the project.

- I used ReentrancyGuard from OpenZeppelin to prevent multiple creation of proposal in few seconds
- I made use of ECDSA.recover from OpenZeppelin for signature verification
- I also prevent replayed signature with the use of nonces whre an integer is mapped to a user's address
- Domain collision was prevented by creating a messagHash with keccak256 of the user address,proposal description, contract address and Nonce
