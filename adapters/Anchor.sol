// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

// One authorized relayer records opaque commitments. Business approvals stay off chain.
contract Anchor {
    event Anchored(bytes32 indexed digest);
    address immutable relayer = msg.sender;
    mapping(bytes32 => bool) public seen;

    function anchor(bytes32 digest) external {
        require(msg.sender == relayer && !seen[digest] && digest != 0);
        seen[digest] = true;
        emit Anchored(digest);
    }
}
