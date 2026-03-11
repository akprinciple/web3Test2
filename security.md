## Security Analysis
Here, I will be taliking about the security practices that I used in the project.

- I used ReentrancyGuard from OpenZeppelin to prevent multiple creation of proposal in few seconds
- I made use of ECDSA.recover from OpenZeppelin for signature verification
- I also prevent replayed signature with the use of nonces whre an integer is mapped to a user's address
- Domain collision was prevented by creating a messagHash with keccak256 of the user address,proposal description, contract address and Nonce
- Users are allowed to claim independently if only the msg.sender is the address in the proposal.
- Reentrancy was added to the claim function but avoid double withdrawal in miliseconds
- the descriptionHash of the proposal and the address of the claimer was nexted with a boolean to prevent reclaiming at he already claimed
- A limit of claim of 100,000 was set to prevent Large treasury drains
