// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract NFTMarketplace is ReentrancyGuard {
    struct Listing {
        uint256 price;
        address seller;
        bool isAuction;
        uint256 auctionEnd;
        uint256 highestBid;
        address highestBidder;
    }

    mapping(address => mapping(uint256 => Listing)) public listings;
    mapping(address => uint256) public balances;

    event Listed(address nftContract, uint256 tokenId, uint256 price, bool isAuction);
    event BidPlaced(address nftContract, uint256 tokenId, uint256 bid);
    event Sold(address nftContract, uint256 tokenId, address buyer, uint256 price);

    function listNFT(address _nftContract, uint256 _tokenId, uint256 _price, bool _isAuction, uint256 _duration) external {
        IERC721 nft = IERC721(_nftContract);
        require(nft.ownerOf(_tokenId) == msg.sender, "Not owner");
        nft.transferFrom(msg.sender, address(this), _tokenId);
        
        listings[_nftContract][_tokenId] = Listing({
            price: _price,
            seller: msg.sender,
            isAuction: _isAuction,
            auctionEnd: _isAuction ? block.timestamp + _duration : 0,
            highestBid: 0,
            highestBidder: address(0)
        });
        emit Listed(_nftContract, _tokenId, _price, _isAuction);
    }

    function bid(address _nftContract, uint256 _tokenId) external payable nonReentrant {
        Listing storage listing = listings[_nftContract][_tokenId];
        require(listing.isAuction, "Not auction");
        require(block.timestamp < listing.auctionEnd, "Auction ended");
        require(msg.value > listing.highestBid, "Bid too low");

        if (listing.highestBidder != address(0)) {
            balances[listing.highestBidder] += listing.highestBid;  // Refund previous bidder
        }
        listing.highestBid = msg.value;
        listing.highestBidder = msg.sender;

        // Extend auction if near end
        if (listing.auctionEnd - block.timestamp < 300) {  // 5 min
            listing.auctionEnd += 300;
        }
        emit BidPlaced(_nftContract, _tokenId, msg.value);
    }

    function executeSale(address _nftContract, uint256 _tokenId) external nonReentrant {
        Listing storage listing = listings[_nftContract][_tokenId];
        uint256 finalPrice;
        address buyer;

        if (listing.isAuction) {
            require(block.timestamp >= listing.auctionEnd, "Auction not ended");
            finalPrice = listing.highestBid;
            buyer = listing.highestBidder;
        } else {
            require(msg.value >= listing.price, "Insufficient funds");
            finalPrice = listing.price;
            buyer = msg.sender;
        }

        // Royalty: Assume 10% to creator (simplified)
        uint256 royalty = finalPrice / 10;
        balances[listing.seller] += finalPrice - royalty;
        // Transfer royalty to creator (not implemented here)

        IERC721(_nftContract).transferFrom(address(this), buyer, _tokenId);
        emit Sold(_nftContract, _tokenId, buyer, finalPrice);
        delete listings[_nftContract][_tokenId];
    }

    function withdraw() external {
        uint256 amount = balances[msg.sender];
        balances[msg.sender] = 0;
        payable(msg.sender).transfer(amount);
    }
}
