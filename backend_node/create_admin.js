const { createAccount } = require("./account_cli");

async function main() {

    const user = await createAccount("admin");

    if (user) {
        console.log(`Administrator created: ${user.email}`);
    }
}

if (require.main === module) {
    main();
}