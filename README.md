# 🗳️ SecureVoting - Decentralized Voting System

A secure and auditable voting system built on Stacks blockchain using Clarity smart contracts. This system ensures transparent, tamper-proof elections with full audit capabilities.

## ✨ Features

- 🔒 **Secure Voting**: Immutable vote recording on blockchain
- 👥 **Voter Registration**: Admin-controlled voter registration system  
- ⚡ **Real-time Results**: Live vote tallying and results
- 🔍 **Full Audit Trail**: Complete transparency and verifiability
- ⏰ **Time-bound Elections**: Configurable voting periods
- 👤 **Multi-admin Support**: Multiple election administrators
- 📊 **Result Analytics**: Detailed vote breakdowns and statistics

## 🚀 Quick Start

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for interaction

### Installation
```bash
git clone https://github.com/helenmusa/Secure-and-Auditable-Voting-System.git
cd Secure-and-Auditable-Voting-System
clarinet check
```

## 📋 Usage Guide

### 1. Creating an Election 🎯
```clarity
(contract-call? .SecureVoting create-election 
    "Presidential Election 2024"
    "Annual presidential election for organization"
    u1440  ;; Duration in blocks (~10 days)
    (list "Alice Johnson" "Bob Smith" "Carol Davis"))
```

### 2. Registering Voters 📝
Only election admins can register voters:
```clarity
(contract-call? .SecureVoting register-voter u1 'SP1234567890ABCDEF...)
```

### 3. Casting Votes 🗳️
Registered voters can cast their vote:
```clarity
(contract-call? .SecureVoting cast-vote u1 "Alice Johnson")
```

### 4. Viewing Results 📊
Check election results (only after finalization):
```clarity
(contract-call? .SecureVoting get-election-results u1)
```

### 5. Election Management 🔧
Extend election duration:
```clarity
(contract-call? .SecureVoting extend-election u1 u144) ;; Add ~1 day
```

Finalize election:
```clarity
(contract-call? .SecureVoting finalize-election u1)
```

## 🏗️ Contract Architecture

### Data Structures

**Elections Map**
- Election metadata, candidates, timing, and status
- Creator and admin management
- Vote counting and finalization state

**Voter Records Map**  
- Individual vote tracking with block height
- Prevents double voting
- Enables audit trail verification

**Registration System**
- Admin-controlled voter registration
- Election-specific voter lists
- Access control enforcement

### Key Functions

| Function | Description | Access Level |
|----------|-------------|--------------|
| `create-election` | Create new election | Public |
| `register-voter` | Register voter for election | Admin Only |
| `cast-vote` | Submit vote for candidate | Registered Voters |
| `finalize-election` | Close and finalize results | Admin Only |
| `get-election-results` | View final results | Public (post-finalization) |

## 🔒 Security Features

- **Double Vote Prevention**: Each voter can only vote once per election
- **Time-bound Voting**: Elections have defined start and end blocks
- **Access Control**: Admin-only functions for election management
- **Immutable Records**: All votes permanently stored on blockchain
- **Audit Trail**: Complete voting history with block heights

## 🔍 Audit & Transparency

The system provides complete transparency through:

- **Public Election Data**: All election parameters are publicly visible
- **Vote Verification**: Anyone can verify individual votes exist
- **Result Validation**: Vote tallies can be independently verified
- **Block Height Tracking**: All votes timestamped with block heights

## 📊 Analytics & Monitoring

### Election Status Checking
```clarity
(contract-call? .SecureVoting is-election-active u1)
(contract-call? .SecureVoting get-current-block)
```

### Vote Breakdown
```clarity
(contract-call? .SecureVoting get-vote-breakdown u1)
```

### Voter Verification  
```clarity
(contract-call? .SecureVoting has-voted u1 'SP1234567890ABCDEF...)
(contract-call? .SecureVoting get-voter-record u1 'SP1234567890ABCDEF...)
```

## ⚠️ Important Notes

- Elections must be finalized before results are viewable
- Voter registration closes when election ends
- Only election creators can add additional admins
- All operations are logged on-chain for full auditability

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## 🤝 Contributing

1. Fork the repository
2. Create feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit changes (`git commit -m 'Add AmazingFeature'`)
4. Push to branch (`git push origin feature/AmazingFeature`)
5. Open Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🙋‍♀️ Support

For questions or support, please open an issue on GitHub or contact the maintainers.

---

*Built with ❤️ on Stacks blockchain for secure, transparent, and auditable voting.*
